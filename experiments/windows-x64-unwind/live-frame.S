    .text

    .globl book_live_outer
    .seh_proc book_live_outer
book_live_outer:
    pushq %rbx
    .seh_pushreg %rbx
    subq $32, %rsp
    .seh_stackalloc 32
    .seh_endprologue
    # Use a saved-register value distinct from the inner frame's input.
    movabsq $0x1122334455667788, %rbx
    movq %rsp, %rdx
    movq %rbx, %r8
    callq book_live_frame
    .globl book_live_outer_resume
book_live_outer_resume:
    addq $32, %rsp
    popq %rbx
    ret
    .seh_endproc

    .seh_proc book_live_frame
book_live_frame:
    pushq %rbx
    .seh_pushreg %rbx
    subq $32, %rsp
    .seh_stackalloc 32
    .seh_endprologue
    movl %ecx, %ebx
    callq book_capture_live
    .globl book_live_frame_resume
book_live_frame_resume:
    leal 3(%rbx), %eax
    addq $32, %rsp
    popq %rbx
    ret
    .seh_endproc
