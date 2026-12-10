#define _GNU_SOURCE
#include <errno.h>
#include <inttypes.h>
#include <linux/bpf.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

static void require(bool passed, const char *action) {
    if (!passed) {
        fprintf(stderr, "%s failed (errno=%d)\n", action, errno);
        exit(EXIT_FAILURE);
    }
}

static int bpf(enum bpf_cmd command, const union bpf_attr *attr) {
    return (int)syscall(SYS_bpf, command, attr, sizeof(*attr));
}

static int create_counter(void) {
    return bpf(BPF_MAP_CREATE, &(union bpf_attr){
        .map_type = BPF_MAP_TYPE_ARRAY,
        .key_size = sizeof(uint32_t),
        .value_size = sizeof(uint64_t),
        .max_entries = 1,
    });
}

static void expect_count(int map, const char *phase, uint64_t expected) {
    uint32_t key = 0;
    uint64_t value = 0;
    require(bpf(BPF_MAP_LOOKUP_ELEM, &(union bpf_attr){
        .map_fd = (uint32_t)map,
        .key = (uintptr_t)&key,
        .value = (uintptr_t)&value,
    }) == 0, "read counter map");
    printf("%s count=%" PRIu64 "\n", phase, value);
    require(value == expected, phase);
}

static int load_program(int map, pid_t pid) {
    // Raw sys_enter arguments are pt_regs pointer and syscall number on this kernel.
    // Inspect only the number and current process identity. Store an aggregate count.
    enum { miss_syscall = 12, miss_process = 9, null_counter = 2 };
    const struct bpf_insn program[] = {
        {BPF_LDX | BPF_DW | BPF_MEM, BPF_REG_6, BPF_REG_1, 8, 0},
        {BPF_JMP | BPF_JNE | BPF_K, BPF_REG_6, 0, miss_syscall, SYS_gettid},
        {BPF_JMP | BPF_CALL, 0, 0, 0, BPF_FUNC_get_current_pid_tgid},
        {BPF_ALU64 | BPF_RSH | BPF_K, BPF_REG_0, 0, 0, 32},
        {BPF_JMP | BPF_JNE | BPF_K, BPF_REG_0, 0, miss_process, pid},
        {BPF_ST | BPF_W | BPF_MEM, BPF_REG_10, 0, -4, 0},
        {BPF_ALU64 | BPF_MOV | BPF_X, BPF_REG_2, BPF_REG_10, 0, 0},
        {BPF_ALU64 | BPF_ADD | BPF_K, BPF_REG_2, 0, 0, -4},
        {BPF_LD | BPF_DW | BPF_IMM, BPF_REG_1, BPF_PSEUDO_MAP_FD, 0, map},
        {0},
        {BPF_JMP | BPF_CALL, 0, 0, 0, BPF_FUNC_map_lookup_elem},
        {BPF_JMP | BPF_JEQ | BPF_K, BPF_REG_0, 0, null_counter, 0},
        {BPF_ALU64 | BPF_MOV | BPF_K, BPF_REG_1, 0, 0, 1},
        {BPF_STX | BPF_DW | BPF_XADD, BPF_REG_0, BPF_REG_1, 0, 0},
        {BPF_ALU64 | BPF_MOV | BPF_K, BPF_REG_0, 0, 0, 0},
        {BPF_JMP | BPF_EXIT, 0, 0, 0, 0},
    };
    char log[4096] = {0};
    int fd = bpf(BPF_PROG_LOAD, &(union bpf_attr){
        .prog_type = BPF_PROG_TYPE_RAW_TRACEPOINT,
        .insns = (uintptr_t)program,
        .insn_cnt = sizeof(program) / sizeof(program[0]),
        .license = (uintptr_t)"GPL",
        .log_level = 1,
        .log_size = sizeof(log),
        .log_buf = (uintptr_t)log,
    });
    if (fd < 0) {
        int saved = errno;
        fprintf(stderr, "BPF_PROG_LOAD errno=%d\n%s\n", saved, log);
        errno = saved;
    }
    return fd;
}

int main(int argc, char *argv[]) {
    bool shell_control = argc == 2 && strcmp(argv[1], "--shell-control") == 0;
    require(argc == 1 || shell_control, "check arguments");
    if (shell_control) {
        require(getuid() != 0, "expected unprivileged shell");
        int map = create_counter();
        int error = map < 0 ? errno : 0;
        printf("nonroot uid=%u pid=%ld map_create_error=%d\n", getuid(), (long)getpid(), error);
        if (map >= 0) close(map);
        require(error == EPERM || error == EACCES, "expected access denial in this shell");
        return EXIT_SUCCESS;
    }

    require(getuid() == 0, "expected owned rooted userdebug emulator");
    pid_t pid = getpid();
    int map = create_counter();
    require(map >= 0, "create map");
    int program = load_program(map, pid);
    require(program >= 0, "load raw tracepoint program");
    printf("root uid=%u map_created=1 program_loaded=1\n", getuid());
    require(syscall(SYS_gettid) == pid, "owned baseline syscall");
    expect_count(map, "loaded_unattached", 0);

    int link = bpf(BPF_RAW_TRACEPOINT_OPEN, &(union bpf_attr){
        .raw_tracepoint = {.name = (uintptr_t)"sys_enter", .prog_fd = (uint32_t)program},
    });
    require(link >= 0, "attach raw sys_enter");
    require(syscall(SYS_gettid) == pid, "owned target syscall");
    expect_count(map, "attached_owned_gettid", 1);
    require(syscall(SYS_getpid) == pid, "owned control syscall");
    expect_count(map, "attached_owned_getpid", 1);

    pid_t child = fork();
    require(child >= 0, "fork control");
    if (child == 0) _exit(syscall(SYS_gettid) > 0 ? 23 : EXIT_FAILURE);
    int status;
    require(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 23,
            "confirm child syscall");
    expect_count(map, "attached_other_tgid_gettid", 1);
    require(close(link) == 0, "close attachment");
    require(syscall(SYS_gettid) == pid, "owned recovery syscall");
    expect_count(map, "detached_owned_gettid", 1);

    require(close(program) == 0 && close(map) == 0, "close program and map");
    puts("child_exit=23 link_removed=1 loaded_fds_closed=1");
    return EXIT_SUCCESS;
}
