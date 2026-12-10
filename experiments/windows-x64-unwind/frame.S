    .text

    .macro frame name, table
    .p2align 4
    .globl \name
\name:
    .if \table
    .seh_proc \name
    .endif
    pushq %rbx
    .if \table
    .seh_pushreg %rbx
    .endif
    .globl \name\()_after_push
\name\()_after_push:
    subq $32, %rsp
    .if \table
    .seh_stackalloc 32
    .seh_endprologue
    .endif
    movl $0xaabbccdd, %ebx
    .globl \name\()_body
\name\()_body:
    leal 3(%rcx), %eax
    nop
    addq $32, %rsp
    .globl \name\()_epilog
\name\()_epilog:
    popq %rbx
    ret
    .globl \name\()_end
\name\()_end:
    .if \table
    .seh_endproc
    .endif
    .endm

    frame book_static_frame, 1
    frame book_registered_frame, 0

    .p2align 4
    .globl book_leaf
book_leaf:
    leal 3(%rcx), %eax
    ret
