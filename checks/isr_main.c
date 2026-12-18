/* Runs isr_probe() against the mon_vecteur it is linked with (tp5's fct_it.s
   or fct_it_incr_decr.s), once for each button combination in pins[], and
   lists every register the handler did not give back. run.sh assembles the
   handler with REG_PINS_ADDR moved to FAKE_PINS, a RAM word, so that every
   path through the handler runs. */
#include <stdio.h>
#include <inttypes.h>

#define FAKE_PINS ((volatile uint32_t *)0x90000)   /* REG_PINS_ADDR, see run.sh */

/* the push buttons BTN0-BTN3 are bits 16-19 of REG_PINS */
static const uint32_t pins[] = {
   0,          /* no button */
   1u << 16,   /* BTN0 */
   1u << 17,   /* BTN1 */
   3u << 16,   /* BTN0 and BTN1 */
   1u << 18,   /* BTN2 */
   1u << 19,   /* BTN3 */
};

extern void isr_probe(uint32_t out[32]);
uint32_t isr_expected_sp;

static const char *const name[32] = {
   "zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2", "s0", "s1", "a0", "a1",
   "a2", "a3", "a4", "a5", "a6", "a7", "s2", "s3", "s4", "s5", "s6", "s7",
   "s8", "s9", "s10", "s11", "t3", "t4", "t5", "t6"
};

/* attente_infinie, in the handler's file, refers to it */
void erreur(void)
{
}

int main(void)
{
   uint32_t r[32];
   int bad = 0;
   for (unsigned k = 0; k < sizeof pins / sizeof pins[0]; k++) {
      *FAKE_PINS = pins[k];
      isr_probe(r);
      for (int i = 1; i < 32; i++) {
         uint32_t want = i == 2 ? isr_expected_sp : 0xA5000000u + (uint32_t)i;
         if (r[i] != want) {
            printf("ISR changed x%d (%s): %08" PRIx32 " -> %08" PRIx32 " (pins %08" PRIx32 ")\n",
                   i, name[i], want, r[i], pins[k]);
            bad++;
         }
      }
   }
   if (bad == 0)
      printf("ISR preserved all registers\n");
   return 0;
}
