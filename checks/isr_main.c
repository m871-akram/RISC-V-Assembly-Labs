/* Runs isr_probe() once against the mon_vecteur it is linked with (tp5's
   fct_it.o or fct_it_incr_decr.o) and lists every register the handler did
   not give back. */
#include <stdio.h>
#include <inttypes.h>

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
   isr_probe(r);
   for (int i = 1; i < 32; i++) {
      uint32_t want = i == 2 ? isr_expected_sp : 0xA5000000u + (uint32_t)i;
      if (r[i] != want) {
         printf("ISR changed x%d (%s): %08" PRIx32 " -> %08" PRIx32 "\n", i, name[i], want, r[i]);
         bad++;
      }
   }
   if (bad == 0)
      printf("ISR preserved all registers\n");
   return 0;
}
