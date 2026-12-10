#include <mach/mach.h>
#include <mach/arm/thread_status.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "server.h"

extern int book_fixture_trap(int);
extern int book_fixture_resume(int);

static mach_port_t endpoint;
static atomic_uint received;
static mach_msg_return_t server_result;

static void require(int condition, const char *phase) {
    if (!condition) {
        fprintf(stderr, "Failed: %s\n", phase);
        exit(1);
    }
}

static void require_mach(kern_return_t result, const char *phase) {
    if (result != KERN_SUCCESS) {
        fprintf(stderr, "Failed: %s: %s (%d)\n", phase, mach_error_string(result), result);
        exit(1);
    }
}

kern_return_t catch_mach_exception_raise(
    mach_port_t port, mach_port_t thread, mach_port_t task, exception_type_t exception,
    mach_exception_data_t code, mach_msg_type_number_t count
) {
    (void)port; (void)thread; (void)task; (void)exception; (void)code; (void)count;
    return KERN_FAILURE;
}

kern_return_t catch_mach_exception_raise_state_identity(
    mach_port_t port, mach_port_t thread, mach_port_t task, exception_type_t exception,
    mach_exception_data_t code, mach_msg_type_number_t count, int *flavor,
    thread_state_t old_state, mach_msg_type_number_t old_count,
    thread_state_t new_state, mach_msg_type_number_t *new_count
) {
    (void)port; (void)thread; (void)task; (void)exception; (void)code; (void)count;
    (void)flavor; (void)old_state; (void)old_count; (void)new_state; (void)new_count;
    return KERN_FAILURE;
}

kern_return_t catch_mach_exception_raise_state(
    mach_port_t port, exception_type_t exception, const mach_exception_data_t code,
    mach_msg_type_number_t count, int *flavor, const thread_state_t old_state,
    mach_msg_type_number_t old_count, thread_state_t new_state, mach_msg_type_number_t *new_count
) {
    if (port != endpoint || exception != EXC_BREAKPOINT || count == 0 ||
        *flavor != ARM_THREAD_STATE64 || old_count != ARM_THREAD_STATE64_COUNT ||
        *new_count < ARM_THREAD_STATE64_COUNT) {
        return KERN_FAILURE;
    }

    arm_thread_state64_t state;
    memcpy(&state, old_state, sizeof state);
    if (arm_thread_state64_get_pc(state) != (uintptr_t)book_fixture_trap) {
        return KERN_FAILURE;
    }
    arm_thread_state64_set_pc_fptr(state, book_fixture_resume);
    memcpy(new_state, &state, sizeof state);
    *new_count = ARM_THREAD_STATE64_COUNT;
    atomic_fetch_add(&received, 1);
    printf("received=EXC_BREAKPOINT flavor=ARM_THREAD_STATE64 expected_pc=1 code0=%lld\n",
        (long long)code[0]);
    return KERN_SUCCESS;
}

static void *receive_once(void *unused) {
    (void)unused;
    server_result = mach_msg_server_once(mach_exc_server, 4096, endpoint, 0);
    return NULL;
}

static unsigned configured_ports(thread_act_t thread) {
    exception_mask_t masks[EXC_TYPES_COUNT];
    mach_port_t ports[EXC_TYPES_COUNT];
    exception_behavior_t behaviors[EXC_TYPES_COUNT];
    thread_state_flavor_t flavors[EXC_TYPES_COUNT];
    mach_msg_type_number_t count = EXC_TYPES_COUNT;
    unsigned valid = 0;
    require_mach(thread_get_exception_ports(thread, EXC_MASK_BREAKPOINT,
        masks, &count, ports, behaviors, flavors), "query breakpoint action");
    for (mach_msg_type_number_t i = 0; i < count; ++i) {
        if (MACH_PORT_VALID(ports[i])) {
            require(ports[i] == endpoint && masks[i] == EXC_MASK_BREAKPOINT &&
                behaviors[i] == (exception_behavior_t)(EXCEPTION_STATE | MACH_EXCEPTION_CODES) &&
                flavors[i] == ARM_THREAD_STATE64, "unexpected existing action");
            ++valid;
            require_mach(mach_port_deallocate(mach_task_self(), ports[i]), "release queried right");
        }
    }
    return valid;
}

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(10);
    thread_act_t thread = mach_thread_self();
    unsigned baseline_ports = configured_ports(thread);
    int baseline = book_fixture_resume(3);
    require(baseline_ports == 0 && baseline == 7, "ordinary baseline");
    printf("baseline=%d breakpoint_ports=%u received=%u\n", baseline, baseline_ports,
        atomic_load(&received));

    require_mach(mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &endpoint),
        "allocate private endpoint");
    require_mach(mach_port_insert_right(mach_task_self(), endpoint, endpoint, MACH_MSG_TYPE_MAKE_SEND),
        "make private send right");
    require_mach(thread_set_exception_ports(thread, EXC_MASK_BREAKPOINT, endpoint,
        (exception_behavior_t)(EXCEPTION_STATE | MACH_EXCEPTION_CODES), ARM_THREAD_STATE64),
        "register current thread action");
    pthread_t receiver;
    require(pthread_create(&receiver, NULL, receive_once, NULL) == 0, "start receiver");
    unsigned installed = configured_ports(thread);
    int control = book_fixture_resume(9);
    unsigned idle = atomic_load(&received);
    require(installed == 1 && control == 13 && idle == 0, "registered but idle control");
    printf("installed=%u control=%d received=%u\n", installed, control, idle);

    int after_trap = book_fixture_trap(3);
    require(pthread_join(receiver, NULL) == 0, "join receiver");
    require_mach(server_result, "send exception reply");
    require(after_trap == baseline && atomic_load(&received) == 1, "trap recovery");
    printf("resumed=%d received=%u\n", after_trap, atomic_load(&received));

    require_mach(thread_set_exception_ports(thread, EXC_MASK_BREAKPOINT, MACH_PORT_NULL,
        EXCEPTION_DEFAULT, THREAD_STATE_NONE), "clear fixture action");
    unsigned restored_ports = configured_ports(thread);
    require_mach(mach_port_deallocate(mach_task_self(), endpoint), "release private send right");
    require_mach(mach_port_mod_refs(mach_task_self(), endpoint, MACH_PORT_RIGHT_RECEIVE, -1),
        "release private receive right");
    require_mach(mach_port_deallocate(mach_task_self(), thread), "release self thread right");
    int restored = book_fixture_resume(3);
    require(restored == baseline && restored_ports == baseline_ports, "restored baseline");
    printf("restored=%d breakpoint_ports=%u received=%u\n", restored, restored_ports,
        atomic_load(&received));
    alarm(0);
    return 0;
}
