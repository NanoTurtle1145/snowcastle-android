.section .rodata
readonly: .quad 0x1234
.text
.global _start
_start:
    // Linux stack alignment, argc and argv terminators.
    mov x3, sp
    mov x4, #15
    ands xzr, x3, x4
    b.ne bad
    ldr x0, [sp]
    cmp x0, #1
    b.ne bad
    ldr x1, [sp, #16]
    cbnz x1, bad
    ldr x1, [sp, #24]
    cbnz x1, bad
    // AT_PHDR, AT_PHENT, AT_PHNUM and AT_PAGESZ.
    ldr x3, [sp, #32]
    cmp x3, #3
    b.ne bad
    ldr x3, [sp, #40]
    cbz x3, bad
    ldr w4, [x3]  // first PHDR type, readable
    cbz w4, bad
    ldr x3, [sp, #80]
    cmp x3, #6
    b.ne bad
    ldr x3, [sp, #88]
    cmp x3, #16384
    b.ne bad
    // 32-bit wraparound, signed overflow, carry and zero.
    mov w3, #0xffffffff
    adds w4, w3, #1
    b.ne bad
    b.cc bad
    cbnz x4, bad
    mov w3, #0x7fffffff
    adds w4, w3, #1
    b.vc bad
    b.pl bad
    b.cs bad
    // ARMv8.0 shift/extend aliases.
    mov x3, #-8
    asr x4, x3, #2
    cmn x4, #2
    b.ne bad
    mov x3, #0x123
    lsl x4, x3, #4
    mov x5, #0x1230
    cmp x4, x5
    b.ne bad
    lsr x4, x4, #4
    cmp x4, x3
    b.ne bad
    mov w3, #0x80
    sxtb x4, w3
    cmn x4, #128
    b.ne bad
    .inst 0xd503249f // BTI j is a HINT on the ARMv8.0 baseline.
    .inst 0xd503233f // PACIASP HINT: no simulated authentication.
    .inst 0xd50323bf // AUTIASP HINT
    // Stack pair stores/loads and call/return.
    mov x3, #41
    mov x4, #42
    stp x3, x4, [sp, #-16]!
    mov x3, #0
    mov x4, #0
    ldp x3, x4, [sp], #16
    cmp x3, #41
    b.ne bad
    cmp x4, #42
    b.ne bad
    bl function
    cmp x5, #123
    b.ne bad
    // Guest read must not write into a non-writable ELF region.
    mov x0, #0
    adr x1, readonly
    mov x2, #1
    mov x8, #63
    svc #0
    cmn x0, #14
    b.ne bad
    // Close guest fd; subsequent write must fail.
    mov x0, #1
    mov x8, #57
    svc #0
    cbnz x0, bad
    mov x0, #1
    adr x1, readonly
    mov x2, #1
    mov x8, #64
    svc #0
    cmn x0, #9
    b.ne bad
    mov x0, #0
    b exit
function:
    mov x5, #123
    ret
bad:
    mov x0, #99
exit:
    mov x8, #94
    svc #0
