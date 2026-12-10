# Offline PE32+ fixture. Both runtime dispatch cells are intentionally null.
        .section .rdata,"dr"
        .p2align 3
        .globl __guard_check_icall_fptr
        .globl __guard_dispatch_icall_fptr
__guard_check_icall_fptr:
        .quad 0
__guard_dispatch_icall_fptr:
        .quad 0

        .globl _load_config_used
_load_config_used:
        .long .Lend - _load_config_used
        .zero 108       # Fields preceding GuardCFCheckFunctionPointer.
        .quad __guard_check_icall_fptr
        .quad __guard_dispatch_icall_fptr
        .quad __guard_fids_table
        .quad __guard_fids_count
        .long __guard_flags
        .zero 44        # Remaining fields through GuardLongJumpTargetCount.
.Lend:
