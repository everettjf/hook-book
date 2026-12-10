.text
.p2align 2
.globl _book_fixture_trap
.globl _book_fixture_resume
_book_fixture_trap:
    brk #0
_book_fixture_resume:
    add w0, w0, #4
    ret
