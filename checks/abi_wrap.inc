/* ABIWRAP name: defines __wrap_<name>, used with ld --wrap=<name> so that
   every call to <name> from another object file goes through it.

   Before the call it saves the caller's s0-s11 and sp and puts sentinel
   values in s0-s11. After the call it checks the sentinels and sp, puts the
   caller's registers back, reports any change through abi_report(), and
   returns with t0-t6 and a2-a7 scrambled (a0/a1 keep the return value):
   any function may leave them that way, so code that keeps a value in one
   of them across a call stops working here instead of by luck.

   The wrapper never moves sp before the call, so arguments passed on the
   stack stay where the callee expects them. The save area is per function:
   a call that arrives while the wrapper is already active (recursion through
   another file) goes straight to the real function, unchecked. */

    .macro ABIWRAP name
    .section .bss.abiarea_\name,"aw",@nobits
    .align 2
abiarea_\name: .skip 68                 /* ra, s0-s11, sp, a0, a1, busy */

    .section .rodata.abiname_\name,"a",@progbits
abiname_\name: .string "\name"

    .section .text.abiwrap_\name,"ax",@progbits
    .globl __wrap_\name
    .align 2
__wrap_\name:
    la   t0, abiarea_\name
    lw   t1, 64(t0)
    beqz t1, 1f
    tail __real_\name                   /* already inside: no check */
1:  li   t1, 1
    sw   t1, 64(t0)
    sw   ra, 0(t0)
    sw   s0, 4(t0)
    sw   s1, 8(t0)
    sw   s2, 12(t0)
    sw   s3, 16(t0)
    sw   s4, 20(t0)
    sw   s5, 24(t0)
    sw   s6, 28(t0)
    sw   s7, 32(t0)
    sw   s8, 36(t0)
    sw   s9, 40(t0)
    sw   s10, 44(t0)
    sw   s11, 48(t0)
    sw   sp, 52(t0)
    li   s0, 0x5EED0000
    li   s1, 0x5EED0001
    li   s2, 0x5EED0002
    li   s3, 0x5EED0003
    li   s4, 0x5EED0004
    li   s5, 0x5EED0005
    li   s6, 0x5EED0006
    li   s7, 0x5EED0007
    li   s8, 0x5EED0008
    li   s9, 0x5EED0009
    li   s10, 0x5EED000A
    li   s11, 0x5EED000B
    call __real_\name
    la   t0, abiarea_\name
    sw   a0, 56(t0)
    sw   a1, 60(t0)
    li   t1, 0                          /* t1 = mask of changed registers */
    li   t2, 0x5EED0000
    beq  s0, t2, 1f
    ori  t1, t1, 0x001
1:  li   t2, 0x5EED0001
    beq  s1, t2, 1f
    ori  t1, t1, 0x002
1:  li   t2, 0x5EED0002
    beq  s2, t2, 1f
    ori  t1, t1, 0x004
1:  li   t2, 0x5EED0003
    beq  s3, t2, 1f
    ori  t1, t1, 0x008
1:  li   t2, 0x5EED0004
    beq  s4, t2, 1f
    ori  t1, t1, 0x010
1:  li   t2, 0x5EED0005
    beq  s5, t2, 1f
    ori  t1, t1, 0x020
1:  li   t2, 0x5EED0006
    beq  s6, t2, 1f
    ori  t1, t1, 0x040
1:  li   t2, 0x5EED0007
    beq  s7, t2, 1f
    ori  t1, t1, 0x080
1:  li   t2, 0x5EED0008
    beq  s8, t2, 1f
    ori  t1, t1, 0x100
1:  li   t2, 0x5EED0009
    beq  s9, t2, 1f
    ori  t1, t1, 0x200
1:  li   t2, 0x5EED000A
    beq  s10, t2, 1f
    ori  t1, t1, 0x400
1:  li   t2, 0x5EED000B
    beq  s11, t2, 1f
    li   t3, 0x800
    or   t1, t1, t3
1:  lw   t2, 52(t0)
    beq  sp, t2, 1f
    li   t3, 0x1000
    or   t1, t1, t3
1:  lw   sp, 52(t0)
    lw   s0, 4(t0)
    lw   s1, 8(t0)
    lw   s2, 12(t0)
    lw   s3, 16(t0)
    lw   s4, 20(t0)
    lw   s5, 24(t0)
    lw   s6, 28(t0)
    lw   s7, 32(t0)
    lw   s8, 36(t0)
    lw   s9, 40(t0)
    lw   s10, 44(t0)
    lw   s11, 48(t0)
    beqz t1, 2f
    la   a0, abiname_\name
    mv   a1, t1
    call abi_report
2:  la   t0, abiarea_\name
    lw   ra, 0(t0)
    lw   a0, 56(t0)
    lw   a1, 60(t0)
    sw   zero, 64(t0)
    li   t0, 0xBAD00005
    li   t1, 0xBAD00006
    li   t2, 0xBAD00007
    li   t3, 0xBAD0001C
    li   t4, 0xBAD0001D
    li   t5, 0xBAD0001E
    li   t6, 0xBAD0001F
    li   a2, 0xBAD0000C
    li   a3, 0xBAD0000D
    li   a4, 0xBAD0000E
    li   a5, 0xBAD0000F
    li   a6, 0xBAD00010
    li   a7, 0xBAD00011
    ret
    .endm
