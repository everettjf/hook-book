    .text
    .globl _guest_begin, _guest_store, _guest_end
_guest_begin:
    mov x0, #42
_guest_store:
    str x0, [x1]
    hvc #0x77
_guest_end:
