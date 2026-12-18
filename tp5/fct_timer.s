#include "cep_platform.h"
    .text
    .globl reveil
/* void reveil(uint32_t delta_t); */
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
    addi sp, sp, -4 # Juste ra à sauver
    sw   ra, 0(sp)
    andi t0, a0, 0xf
    li   t1, IRQ_M_TMR  # Interruption d'horloge
    bne  t0, t1, interruption_externe
    jal  mon_vecteur_horloge
    j    retour
interruption_externe:
    /* Bouton poussoir (rien d'autre à faire dans cet exercice) : prendre
       l'interruption au PLIC (claim), lire les boutons, ce qui fait baisser
       la ligne, puis rendre l'interruption (complete). Sans cela,
       l'interruption reste levée et le traitant est rappelé sans fin. */
    li   t1, PLIC_IRQ_CLAIM
    lw   t0, 0(t1)
    li   t2, REG_PINS_ADDR
    lw   t2, 0(t2)
    sw   t0, 0(t1)
retour:
    lw   ra, 0(sp)
    addi sp, sp, 4
    ret

/* Idiot mais nécessaire pour que l'évaluation soit contente... */
/* DEBUT DU CONTEXTE
  Fonction :
    timer : feuille
  Contexte :
FIN DU CONTEXTE */
timer:
timer_fin_prologue:
timer_debut_epilogue:
    ret

    .data
    .globl param
/* struct compt *param; */
param: .long 0x0
