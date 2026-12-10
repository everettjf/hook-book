#include <mach/mach.h>
#include <mach/exception_types.h>
#include <stdio.h>

static kern_return_t inspect_task(void) {
    exception_mask_t masks[EXC_TYPES_COUNT] = {0};
    mach_port_t handlers[EXC_TYPES_COUNT] = {0};
    exception_behavior_t behaviors[EXC_TYPES_COUNT] = {0};
    thread_state_flavor_t flavors[EXC_TYPES_COUNT] = {0};
    mach_msg_type_number_t count = EXC_TYPES_COUNT;
    const kern_return_t status = task_get_exception_ports(
        mach_task_self(), EXC_MASK_BREAKPOINT, masks, &count, handlers, behaviors, flavors);
    if (status != KERN_SUCCESS) {
        printf("task query failed: %d\n", status);
        return status;
    }
    unsigned valid = 0;
    for (mach_msg_type_number_t index = 0; index < count; ++index) {
        if ((masks[index] & EXC_MASK_BREAKPOINT) && MACH_PORT_VALID(handlers[index])) {
            ++valid;
        }
        if (MACH_PORT_VALID(handlers[index])) {
            mach_port_deallocate(mach_task_self(), handlers[index]);
        }
    }
    printf("task status=%d returned=%u valid_breakpoint_ports=%u\n", status, count, valid);
    return KERN_SUCCESS;
}

static kern_return_t inspect_thread(void) {
    exception_mask_t masks[EXC_TYPES_COUNT] = {0};
    mach_port_t handlers[EXC_TYPES_COUNT] = {0};
    exception_behavior_t behaviors[EXC_TYPES_COUNT] = {0};
    thread_state_flavor_t flavors[EXC_TYPES_COUNT] = {0};
    mach_msg_type_number_t count = EXC_TYPES_COUNT;
    const thread_t self = mach_thread_self();
    const kern_return_t status = thread_get_exception_ports(
        self, EXC_MASK_BREAKPOINT, masks, &count, handlers, behaviors, flavors);
    mach_port_deallocate(mach_task_self(), self);
    if (status != KERN_SUCCESS) {
        printf("thread query failed: %d\n", status);
        return status;
    }
    unsigned valid = 0;
    for (mach_msg_type_number_t index = 0; index < count; ++index) {
        if ((masks[index] & EXC_MASK_BREAKPOINT) && MACH_PORT_VALID(handlers[index])) {
            ++valid;
        }
        if (MACH_PORT_VALID(handlers[index])) {
            mach_port_deallocate(mach_task_self(), handlers[index]);
        }
    }
    printf("thread status=%d returned=%u valid_breakpoint_ports=%u\n", status, count, valid);
    return KERN_SUCCESS;
}

__attribute__((noinline)) int book_breakpoint_score(int value) {
    return value * 2 + 1;
}

__attribute__((noinline)) static int local_control(int value) {
    return value + 10;
}

int main(void) {
    const kern_return_t task_status = inspect_task();
    const kern_return_t thread_status = inspect_thread();
    const int first = book_breakpoint_score(3);
    const int second = book_breakpoint_score(4);
    const int control = local_control(3);
    printf("first=%d second=%d control=%d\n", first, second, control);
    return task_status != KERN_SUCCESS || thread_status != KERN_SUCCESS ||
        first != 7 || second != 9 || control != 13;
}
