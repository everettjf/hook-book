#include <Hypervisor/Hypervisor.h>
#include <inttypes.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

extern const unsigned char guest_begin[], guest_store[], guest_end[];

enum {
    code_address = 0x40000000,
    data_address = 0x40004000,
    page_size = 0x4000,
    el1h_masked = 0x3c5,
    hvc_aarch64 = 0x16,
    lower_el_data_abort = 0x24,
    write_not_read = 1 << 6,
    permission_fault_level_3 = 0xf,
};
static const hv_memory_flags_t writable = HV_MEMORY_READ | HV_MEMORY_WRITE;

static void require(bool assertion, const char *message) {
    if (!assertion) {
        fprintf(stderr, "%s\n", message);
        exit(EXIT_FAILURE);
    }
}

static void check_hv(const char *operation, hv_return_t status) {
    if (status != HV_SUCCESS) {
        fprintf(stderr, "%s failed: %#x\n", operation, (unsigned int)status);
        exit(EXIT_FAILURE);
    }
}

static void start_guest(hv_vcpu_t vcpu, hv_ipa_t destination) {
    check_hv("write PC", hv_vcpu_set_reg(vcpu, HV_REG_PC, code_address));
    check_hv("write X0", hv_vcpu_set_reg(vcpu, HV_REG_X0, 0));
    check_hv("write X1", hv_vcpu_set_reg(vcpu, HV_REG_X1, destination));
}

static void observe(const char *phase, hv_vcpu_t vcpu, const hv_vcpu_exit_t *record,
                    const uint64_t *data, hv_ipa_t destination, bool should_store) {
    check_hv("run vCPU", hv_vcpu_run(vcpu));
    require(record->reason == HV_EXIT_REASON_EXCEPTION, "unexpected exit reason");
    uint64_t pc, x0;
    check_hv("read PC", hv_vcpu_get_reg(vcpu, HV_REG_PC, &pc));
    check_hv("read X0", hv_vcpu_get_reg(vcpu, HV_REG_X0, &x0));
    const hv_vcpu_exit_exception_t info = record->exception;
    const uint64_t exception_class = (info.syndrome >> 26) & 0x3f;
    const uint64_t store_pc = code_address + (uintptr_t)guest_store - (uintptr_t)guest_begin;
    const uint64_t marker_pc = code_address + (uintptr_t)guest_end - (uintptr_t)guest_begin;
    printf("%s ec=%#" PRIx64 " syndrome=%#" PRIx64 " ipa=%#" PRIx64
           " va=%#" PRIx64 " pc=%#" PRIx64 " x0=%" PRIu64 " data=%" PRIu64 ",%" PRIu64 "\n",
           phase, exception_class, info.syndrome, info.physical_address,
           info.virtual_address, pc, x0, data[0], data[1]);
    require(x0 == 42, "guest register was not set by the fixture");
    if (should_store) {
        require(exception_class == hvc_aarch64 && (info.syndrome & 0xffff) == 0x77
                && pc == marker_pc, "expected the guest's hypercall marker");
        size_t target = (destination - data_address) / sizeof(*data);
        require(data[target] == 42 && data[1 - target] == 0, "unexpected guest data after store");
    } else {
        require(exception_class == lower_el_data_abort && (info.syndrome & write_not_read)
                && (info.syndrome & 0x3f) == permission_fault_level_3
                && info.physical_address == destination && info.virtual_address == destination
                && pc == store_pc, "expected a write permission exit at the store");
        require(data[0] == 0 && data[1] == 0, "blocked write changed guest data");
    }
}

int main(int argc, char *argv[]) {
    if (argc == 2 && !strcmp(argv[1], "--entitlement-control")) {
        hv_return_t status = hv_vm_create(NULL);
        if (status == HV_SUCCESS) {
            check_hv("destroy control VM", hv_vm_destroy());
        }
        printf("without_entitlement vm_create=%#x\n", (unsigned int)status);
        require(status == HV_DENIED, "expected entitlement denial");
        return EXIT_SUCCESS;
    }

    require(sysconf(_SC_PAGESIZE) == page_size, "fixture expects 16 KiB host pages");
    check_hv("create VM", hv_vm_create(NULL));
    void *code = mmap(NULL, page_size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
    uint64_t *data = mmap(NULL, page_size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
    require(code != MAP_FAILED && data != MAP_FAILED, "allocate guest backing memory");
    size_t code_size = (uintptr_t)guest_end - (uintptr_t)guest_begin;
    require(code_size == 3 * sizeof(uint32_t), "unexpected guest code size");
    memcpy(code, guest_begin, code_size);
    check_hv("map code", hv_vm_map(code, code_address, page_size, HV_MEMORY_READ | HV_MEMORY_EXEC));
    check_hv("map data", hv_vm_map(data, data_address, page_size, writable));

    hv_vcpu_t vcpu;
    hv_vcpu_exit_t *record;
    check_hv("create vCPU", hv_vcpu_create(&vcpu, &record, NULL));
    check_hv("mask timer", hv_vcpu_set_vtimer_mask(vcpu, true));
    check_hv("write CPSR", hv_vcpu_set_reg(vcpu, HV_REG_CPSR, el1h_masked));
    uint64_t sctlr;
    check_hv("read SCTLR_EL1", hv_vcpu_get_sys_reg(vcpu, HV_SYS_REG_SCTLR_EL1, &sctlr));
    require(!(sctlr & 1) && data[0] == 0 && data[1] == 0, "expected MMU off and zeroed data");
    puts("page_bytes=16384 guest_stage1_mmu=off initial_data=0,0");

    start_guest(vcpu, data_address);
    observe("writable", vcpu, record, data, data_address, true);

    data[0] = 0;
    check_hv("protect page", hv_vm_protect(data_address, page_size, HV_MEMORY_READ));
    start_guest(vcpu, data_address);
    observe("protected", vcpu, record, data, data_address, false);
    const hv_ipa_t neighbor = data_address + sizeof(*data);
    start_guest(vcpu, neighbor);
    observe("protected_neighbor", vcpu, record, data, neighbor, false);

    check_hv("restore page", hv_vm_protect(data_address, page_size, writable));
    observe("resumed_neighbor", vcpu, record, data, neighbor, true);
    data[1] = 0;
    start_guest(vcpu, data_address);
    observe("rerun_original", vcpu, record, data, data_address, true);

    check_hv("destroy vCPU", hv_vcpu_destroy(vcpu));
    check_hv("unmap code", hv_vm_unmap(code_address, page_size));
    check_hv("unmap data", hv_vm_unmap(data_address, page_size));
    check_hv("destroy VM", hv_vm_destroy());
    require(munmap(code, page_size) == 0 && munmap(data, page_size) == 0, "release backing memory");
    check_hv("recreate VM", hv_vm_create(NULL));
    check_hv("destroy recreated VM", hv_vm_destroy());
    puts("teardown_complete=1 vm_recreated=1");
    return EXIT_SUCCESS;
}
