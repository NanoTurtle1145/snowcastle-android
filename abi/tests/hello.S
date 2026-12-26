.section .rodata
message: .ascii "hello from AArch64 Linux\n"
.equ message_len, .-message
.bss
buffer: .skip 16
.global _start
.text
_start:
    ldr x0, [sp]
    cmp x0, #2
    b.ne wrong
    ldr x1, [sp, #16]  // argv[1]
    ldrb w2, [x1]
    cmp w2, #88        // X
    b.ne wrong
    mov x8, #172
    svc #0
    cmp x0, #0
    b.le wrong
    mov x8, #999
    svc #0
    cmn x0, #38        // unknown syscall
    b.ne wrong
    mov x0, #1
    mov x1, #1
    mov x2, #1
    mov x8, #64
    svc #0
    cmn x0, #14        // invalid guest pointer
    b.ne wrong
    mov x0, #0
    adr x1, buffer
    mov x2, #1
    mov x8, #63
    svc #0
    cmp x0, #1
    b.ne wrong
    adr x1, buffer
    ldrb w2, [x1]
    cmp w2, #65
    b.ne wrong
    mov x0, #1
    adr x1, message
    mov x2, #message_len
    mov x8, #64
    svc #0
    mov x3, #message_len
    cmp x0, x3
    b.ne wrong
    mov x0, #7
    b done
wrong:
    mov x0, #99
done:
    mov x8, #93
    svc #0
