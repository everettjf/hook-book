.intel_syntax noprefix
.code16
.text

    cli
    xor ax, ax
    mov ds, ax
    mov cx, 2
    mov al, BOOK_CHOICE
    test al, al
    jnz changed
    jmp baseline

.org 0x30
baseline:
    mov byte ptr [0x7000], 0x2a
    loop baseline
    mov al, 'A'
    jmp ready

.org 0x40
changed:
    mov byte ptr [0x7000], 0x2b
    loop changed
    mov al, 'B'

ready:
    out 0xe9, al
halted:
    hlt
    jmp halted

.org 510
.word 0xaa55
