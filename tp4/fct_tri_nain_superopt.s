/*
void tri_nain(int32_t tab[], uint32_t taille)
{
    uint32_t i = 0;
    while(i < taille - 1) {
        if (tab[i] > tab[i+1]) {
            int32_t tmp = tab[i];
            tab[i] = tab[i+1];
            tab[i + 1] = tmp;
            if (i > 0) {
                i = i - 1;
            }
        } else {
            i = i + 1;
        }
    }
}
*/

    .text
    .globl tri_nain_superopt
/* Version encore plus optimisée sans rien respecter (tout se perd ma bonne dame !).

Optimisations effectuées:
  - Partage des lectures mémoires et des calculs d'adresses
  - Calcul de taille - 1 en dehors de la boucle
  - Plus d'indice i : un pointeur addr sur tab[i], comparé à l'adresse de
    tab[taille - 1] calculée une seule fois (i > 0 devient addr != tab)
  - Une seule lecture mémoire par pas : la valeur du voisin, déjà lue, reste
    dans un registre (en avançant, tab[i+1] devient tab[i] ; en reculant,
    l'élément échangé reste tab[i+1])
  - Comparaison en bas de boucle : pas de saut inconditionnel pour avancer
  - Après un échange en i == 0, tab[0] < tab[1] est sûr : on avance
    directement, sans relire ni recomparer
  - Feuille qui n'utilise que des registres t et a : rien à sauvegarder,
    pas de pile (s0-s11 appartiennent à l'appelant, cf. bugbuster.md)
*/

/* DEBUT DU CONTEXTE
Fonction :
    tri_nain_superopt : feuille
Contexte :
    tab          : registre a0
    taille       : registre a1
    addr         : registre t0  # &tab[i], remplace i
    dernier      : registre t1  # &tab[taille - 1]
    val_i        : registre t2  # tab[i]
    val_i_plus_1 : registre t3  # tab[i+1]
FIN DU CONTEXTE */

tri_nain_superopt:
tri_nain_superopt_fin_prologue:         /* Prologue vide */
    mv      t0, a0                      /* addr = &tab[0] */
    addi    t1, a1, -1
    slli    t1, t1, 2
    add     t1, a0, t1                  /* dernier = &tab[taille - 1] */
    bgeu    t0, t1, fin                 /* taille <= 1 : rien à trier */
    lw      t2, 0(t0)                   /* val_i = tab[0] */
    lw      t3, 4(t0)                   /* val_i_plus_1 = tab[1] */
    j       compare

avance:                                 /* i = i + 1 */
    mv      t2, t3                      /* l'ancien tab[i+1] devient tab[i] */
avance_sans_copie:                      /* val_i contient déjà le nouveau tab[i] */
    addi    t0, t0, 4
    bgeu    t0, t1, fin                 /* while (i < taille - 1) */
    lw      t3, 4(t0)                   /* seule lecture : tab[i+1] */
compare:
    ble     t2, t3, avance              /* if (tab[i] > tab[i+1]) ... else i++ */
echange:
    sw      t3, 0(t0)                   /* tab[i] = tab[i+1] */
    sw      t2, 4(t0)                   /* tab[i+1] = tmp */
    beq     t0, a0, avance_sans_copie   /* i == 0 : val_i = tab[1], on avance */
    addi    t0, t0, -4                  /* i = i - 1 */
    lw      t2, 0(t0)                   /* seule lecture : tab[i] (tab[i+1] est dans t3) */
    bgt     t2, t3, echange             /* if (tab[i] > tab[i+1]) */
    j       avance

fin:
tri_nain_superopt_debut_epilogue:       /* Épilogue vide */
    ret
