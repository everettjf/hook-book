#include <inttypes.h>
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include <qemu-plugin.h>

QEMU_PLUGIN_EXPORT int qemu_plugin_version = QEMU_PLUGIN_VERSION;

enum { BASELINE_ADDRESS = 0x7c30, CHANGED_ADDRESS = 0x7c40 };

struct marker {
    uint64_t address;
    _Atomic unsigned translations;
    _Atomic unsigned executions;
};

static struct marker markers[] = {
    { BASELINE_ADDRESS, 0, 0 },
    { CHANGED_ADDRESS, 0, 0 },
};

static void executed(unsigned int cpu, void *data) {
    (void)cpu;
    struct marker *marker = data;
    atomic_fetch_add_explicit(&marker->executions, 1, memory_order_relaxed);
}

static void translated(struct qemu_plugin_tb *block, void *data) {
    (void)data;
    for (size_t i = 0; i < qemu_plugin_tb_n_insns(block); i++) {
        struct qemu_plugin_insn *insn = qemu_plugin_tb_get_insn(block, i);
        const uint64_t address = qemu_plugin_insn_vaddr(insn);
        for (size_t j = 0; j < sizeof(markers) / sizeof(markers[0]); j++) {
            struct marker *marker = &markers[j];
            if (address == marker->address) {
                atomic_fetch_add_explicit(&marker->translations, 1, memory_order_relaxed);
                qemu_plugin_register_vcpu_insn_exec_cb(
                    insn, executed, QEMU_PLUGIN_CB_NO_REGS, marker);
            }
        }
    }
}

static void summarize(void *data) {
    (void)data;
    for (size_t i = 0; i < sizeof(markers) / sizeof(markers[0]); i++) {
        const struct marker *marker = &markers[i];
        char line[120];
        snprintf(line, sizeof(line), "guest_pc=0x%" PRIx64 " translated=%u executed=%u\n",
                 marker->address, atomic_load(&marker->translations),
                 atomic_load(&marker->executions));
        qemu_plugin_outs(line);
    }
}

QEMU_PLUGIN_EXPORT int qemu_plugin_install(qemu_plugin_id_t id, const qemu_info_t *info,
                                          int argc, char **argv) {
    (void)argv;
    if (!info->system_emulation || strcmp(info->target_name, "x86_64") != 0 || argc != 0) {
        return -1;
    }
    qemu_plugin_register_vcpu_tb_trans_cb(id, translated, NULL);
    qemu_plugin_register_atexit_cb(id, summarize, NULL);
    return 0;
}
