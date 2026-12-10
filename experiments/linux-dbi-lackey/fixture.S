.text
.global _start
.type _start, %function
_start:
    // Select one owned call path from argv[1].
    ldr x9, [sp, #16]
    ldrb w9, [x9]
    cmp w9, #'A'
    b.ne 2f
    mov w19, #3
1:
    mov w0, #3
    bl book_score
    subs w19, w19, #1
    b.ne 1b
    b 3f
2:
    mov w0, #3
    bl book_sibling
3:
    adrp x1, result
    add x1, x1, :lo12:result
    add w0, w0, #'0'
    strb w0, [x1, #7]
    mov x0, #1
    mov x2, #9
    mov x8, #64
    svc #0
    mov x0, #0
    mov x8, #93
    svc #0
.size _start, .-_start

.global book_score
.type book_score, %function
book_score:
    lsl w0, w0, #1
    adrp x9, book_score_cell
    str w0, [x9, :lo12:book_score_cell]
    ret
.size book_score, .-book_score

.global book_sibling
.type book_sibling, %function
book_sibling:
    add w0, w0, #5
    adrp x9, book_sibling_cell
    str w0, [x9, :lo12:book_sibling_cell]
    ret
.size book_sibling, .-book_sibling

.data
result:
    .ascii "result=0\n"

.bss
.p2align 2
.global book_score_cell
book_score_cell:
    .skip 4
.global book_sibling_cell
book_sibling_cell:
    .skip 4
