#include "cep_platform.h"
    .text
    .globl reveil
/* void reveil(uint32_t delta_t); (reprise de fct_timer.s) */
reveil:
    # lire le timer actuel (64 bits à CLINT_TIMER_LOW / CLINT_TIMER_HI).
    # Sur 32 bits il faut deux lectures, et la partie basse peut déborder
    # entre les deux : lire 0xffffffff puis la partie haute déjà incrémentée
    # donne une date fausse de 2^32 tics (7 minutes). On lit haut, bas, puis
    # haut à nouveau ; si la partie haute a changé, on recommence.
    li   t0, CLINT_TIMER_LOW
relire_timer:
    lw   t2, 4(t0)       # partie haute
    lw   t1, 0(t0)       # partie basse
    lw   t3, 4(t0)       # partie haute, relue
    bne  t2, t3, relire_timer

    # ajouter delta_t (a0) à la partie basse, propager la retenue
    add  t1, t1, a0
    sltu t3, t1, a0      # t3 = 1 si débordement
    add  t2, t2, t3

    # écrire dans CLINT_TIMER_CMP (écrire d'abord la partie haute pour éviter
    # une fausse alarme si la partie basse actuelle > nouvelle partie basse)
    li   t0, CLINT_TIMER_CMP_LO
    li   t3, 0x7fffffff
    sw   t3, 4(t0)       # CMP_HI = max pour désarmer temporairement
    sw   t1, 0(t0)       # CMP_LO
    sw   t2, 4(t0)       # CMP_HI réel
    ret

    .globl gestion_interruptions
gestion_interruptions:
    addi sp, sp, -16 # ra, et les boutons lus (à garder pendant printf)
    sw   ra, 12(sp)
    andi t0, a0, 0xf
    li   t1, IRQ_M_TMR  # Interruption d'horloge
    bne  t0, t1, interruption_externe
    jal  mon_vecteur_horloge
    j    retour
interruption_externe:
    /* prendre l'interruption au PLIC (claim), lire les boutons, ce qui fait
       baisser la ligne, puis rendre l'interruption (complete) */
    li   t1, PLIC_IRQ_CLAIM
    lw   t0, 0(t1)
    li   t2, REG_PINS_ADDR
    lw   t2, 0(t2)
    sw   t0, 0(t1)
    sw   t2, 8(sp)      /* btns en pile : printf peut écraser t0-t6 et a0-a7 */
    /* printf("Traitant d'interruption\tbtns  : Appel n° %u\n", param->tics); */
    la   a0, message_btns
    la   t0, param
    lw   t0, 0(t0)
    lw   a1, 0(t0)
    jal  printf
    /* Les boutons poussoirs BTN0 à BTN3 sont les bits 16 à 19 de REG_PINS
       (les bits 0 à 3 sont les interrupteurs) : on les ramène en bits 0 à 3. */
    lw   t2, 8(sp)
    srli t2, t2, 16
    /* BTN0 : remise à zéro, BTN1 : compter, BTN2 : décompter, sinon : arrêt
       (dans l'ordre de la version C du traitant, dans timer_papl.c) */
    la   t0, param
    lw   t0, 0(t0)      /* t0 = param */
    andi t1, t2, 0x1
    beqz t1, pas_btn0
    sw   zero, 0(t0)    /* BTN0 : param->tics = 0 */
    j    retour
pas_btn0:
    andi t1, t2, 0x2
    beqz t1, pas_btn1
    la   t1, incremente
    sw   t1, 4(t0)      /* BTN1 : param->sens = incremente */
    j    retour
pas_btn1:
    andi t1, t2, 0x4
    beqz t1, pas_btn2
    la   t1, decremente
    sw   t1, 4(t0)      /* BTN2 : param->sens = decremente */
    j    retour
pas_btn2:
    la   t1, bulle
    sw   t1, 4(t0)      /* sinon : param->sens = bulle */
retour:
    lw   ra, 12(sp)
    addi sp, sp, 16
    ret

    .section .rodata
message_btns: .string "Traitant d'interruption\tbtns  : Appel n° %u\n"

    .data
    .globl param
/* struct compt *param; */
param: .long 0x0
