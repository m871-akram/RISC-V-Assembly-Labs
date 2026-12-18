/* void isr_probe(uint32_t out[32]);

   Enters mon_vecteur the way a trap leaves the CPU (mepc = return point,
   MPP = machine mode, MPIE = 0 so interrupts stay off after mret), with every
   register except zero and sp holding 0xA50000nn, nn being the register
   number. When the handler's mret comes back, all 32 registers are stored in
   out[]; out[2] is sp. The sp the handler must give back is left in
   isr_expected_sp (defined in isr_main.c). An interrupt handler interrupts
   code that is not expecting a call, so every one of them must come back.

   (Comments use the C syntax: tp5 assembles through cpp.) */
    .text
    .globl isr_probe
isr_probe:
    addi sp, sp, -64
    sw   ra, 0(sp)
    sw   s0, 4(sp)
    sw   s1, 8(sp)
    sw   s2, 12(sp)
    sw   s3, 16(sp)
    sw   s4, 20(sp)
    sw   s5, 24(sp)
    sw   s6, 28(sp)
    sw   s7, 32(sp)
    sw   s8, 36(sp)
    sw   s9, 40(sp)
    sw   s10, 44(sp)
    sw   s11, 48(sp)
    sw   gp, 52(sp)
    sw   tp, 56(sp)
    sw   a0, 60(sp)
    la   t0, isr_expected_sp
    sw   sp, 0(t0)
    la   t0, 1f
    csrw mepc, t0
    li   t0, 0x1800
    csrs mstatus, t0
    li   t0, 0x80
    csrc mstatus, t0
    li   x1, 0xA5000001
    li   x3, 0xA5000003
    li   x4, 0xA5000004
    li   x5, 0xA5000005
    li   x6, 0xA5000006
    li   x7, 0xA5000007
    li   x8, 0xA5000008
    li   x9, 0xA5000009
    li   x10, 0xA500000A
    li   x11, 0xA500000B
    li   x12, 0xA500000C
    li   x13, 0xA500000D
    li   x14, 0xA500000E
    li   x15, 0xA500000F
    li   x16, 0xA5000010
    li   x17, 0xA5000011
    li   x18, 0xA5000012
    li   x19, 0xA5000013
    li   x20, 0xA5000014
    li   x21, 0xA5000015
    li   x22, 0xA5000016
    li   x23, 0xA5000017
    li   x24, 0xA5000018
    li   x25, 0xA5000019
    li   x26, 0xA500001A
    li   x27, 0xA500001B
    li   x28, 0xA500001C
    li   x29, 0xA500001D
    li   x30, 0xA500001E
    li   x31, 0xA500001F
    j    mon_vecteur
1:  addi sp, sp, -128
    sw   x1, 4(sp)
    sw   x3, 12(sp)
    sw   x4, 16(sp)
    sw   x5, 20(sp)
    sw   x6, 24(sp)
    sw   x7, 28(sp)
    sw   x8, 32(sp)
    sw   x9, 36(sp)
    sw   x10, 40(sp)
    sw   x11, 44(sp)
    sw   x12, 48(sp)
    sw   x13, 52(sp)
    sw   x14, 56(sp)
    sw   x15, 60(sp)
    sw   x16, 64(sp)
    sw   x17, 68(sp)
    sw   x18, 72(sp)
    sw   x19, 76(sp)
    sw   x20, 80(sp)
    sw   x21, 84(sp)
    sw   x22, 88(sp)
    sw   x23, 92(sp)
    sw   x24, 96(sp)
    sw   x25, 100(sp)
    sw   x26, 104(sp)
    sw   x27, 108(sp)
    sw   x28, 112(sp)
    sw   x29, 116(sp)
    sw   x30, 120(sp)
    sw   x31, 124(sp)
    addi t0, sp, 128
    sw   t0, 8(sp)
    lw   t1, 128+60(sp)
    li   t2, 0
2:  add  t3, sp, t2
    lw   t4, 0(t3)
    add  t3, t1, t2
    sw   t4, 0(t3)
    addi t2, t2, 4
    li   t3, 128
    bne  t2, t3, 2b
    addi sp, sp, 128
    lw   ra, 0(sp)
    lw   s0, 4(sp)
    lw   s1, 8(sp)
    lw   s2, 12(sp)
    lw   s3, 16(sp)
    lw   s4, 20(sp)
    lw   s5, 24(sp)
    lw   s6, 28(sp)
    lw   s7, 32(sp)
    lw   s8, 36(sp)
    lw   s9, 40(sp)
    lw   s10, 44(sp)
    lw   s11, 48(sp)
    lw   gp, 52(sp)
    lw   tp, 56(sp)
    addi sp, sp, 64
    ret
