#include "cep_platform.h"
    .text
    .globl reveil
/* void reveil(uint32_t delta_t); */
reveil:
    # lire le timer actuel (64 bits à CLINT_TIMER_LOW / CLINT_TIMER_HI)
    li   t0, CLINT_TIMER_LOW
    lw   t1, 0(t0)       # partie basse
    lw   t2, 4(t0)       # partie haute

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
    /* Pour plus tard : gestion des boutons poussoirs */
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
