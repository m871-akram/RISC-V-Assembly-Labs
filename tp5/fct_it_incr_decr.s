#include "cep_platform.h"
/*
uint8_t blink;
void mon_vecteur(void)
{
    - Sauvegarde en pile des registres utilisés dans le traitant
    - lecture des boutons poussoirs pour faire baisser l'interruption externe
    - lecture du registre claim acquitter l'interruption au niveau du contrôleur
    - blink = ~blink  # à remplacer par ce que demande l'énoncé !
    - ecriture de blink sur les LED (adresse 0x30000000)
    - Restauration des registres sauvegardés
    - Retour de traitant (instruction mret)
}
*/

    .text
    .globl mon_vecteur
    .align 2

mon_vecteur:
    /* sauvegarde en pile des registres utilisés dans le traitant */
    addi sp, sp, -12
    sw   t0, 0(sp)
    sw   t1, 4(sp)
    sw   t2, 8(sp)
    /* lecture du registre claim : le PLIC nous confie l'interruption et rend
       son numéro (2, les boutons) */
    li   t1, PLIC_IRQ_CLAIM
    lw   t0, 0(t1)
    /* lecture des boutons poussoirs pour faire baisser l'interruption au
       niveau du périphérique */
    li   t2, REG_PINS_ADDR
    lw   t2, 0(t2)
    /* complete : réécrire ce numéro signale au PLIC la fin du traitement ;
       sans cela, il ne transmet plus les interruptions des boutons */
    sw   t0, 0(t1)
    /* lire blink */
    la   t1, blink
    lbu  t0, (t1)
    /* BTN0 → incrémenter, BTN1 → décrémenter, autres boutons → rien.
       Les boutons poussoirs sont les bits 16 à 19 de REG_PINS (les bits 0 à
       3 sont les interrupteurs). Seuls t0, t1 et t2 sont sauvegardés : le
       traitant ne doit utiliser aucun autre registre. */
    srli t2, t2, 16
    andi t2, t2, 0x3
    beqz t2, fin_traitant       /* ni BTN0 ni BTN1 */
    andi t2, t2, 0x1
    bnez t2, incrementer        /* BTN0 */
    addi t0, t0, -1             /* BTN1 */
    j    fin_traitant
incrementer:
    addi t0, t0, 1
fin_traitant:
    andi t0, t0, 0xF    /* garder sur 4 bits */
    sb   t0, (t1)

    /* écriture de blink sur les LED

       Les deux premières instructions qui suivent sont une version optimisée de
            li   t1, REG_LEDS_ADDR
            sb   t0, 0(t1)
       En effet, (%hi( ) et %lo( ) sont des macros qui sélectionnent des parties
       de la constante REG_LEDS_ADDR. On peut donc faire l'écriture en 2
       instructions plutôt que 3.
       C'est ainsi qu'est traduite la pseudo-instruction
            sb   t0, REG_LEDS_ADDR, t1
    */
    lui  t1, %hi(REG_LEDS_ADDR)
    sb   t0, %lo(REG_LEDS_ADDR)(t1)
    /* restauration des registres sauvegardés */
    lw   t0, 0(sp)
    lw   t1, 4(sp)
    lw   t2, 8(sp)
    addi sp, sp, 12
    /* retour vers l'instruction interrompue (mret) */
retour_traitant_interruption:
    mret

/* fonction d'attente fournie permettant de lever certaines erreurs */
    .globl attente_infinie
attente_infinie:
    mv   t0, zero
    mv   t1, zero
    mv   t2, zero
boucle:
    bne  t0, t2, erreur
    addi t0,t0,1
    bne  t1, t2, erreur
    addi t1,t1,1
    bne  t0, t1, erreur
    addi t2,t2,1
    j    boucle

    .data
/* uint8_t blink; */
blink:  .byte 0
