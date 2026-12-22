/* val_binaire against its C version (tp2/fct_val_binaire.s, header comment)
   on bytes the lab's test never passes: 0x80-0xFF. The parameters are
   uint8_t, so the assembly must zero-extend them (lbu, not lb), and the
   result is a uint16_t, which the psABI wants zero-extended to 32 bits in a0.
   The function is declared here with a 32-bit result so that the test sees
   all of a0, not only what the C caller would keep. */
#include <stdio.h>
#include <stdlib.h>
#include <inttypes.h>

extern uint32_t val_binaire(uint8_t, uint8_t, uint8_t, uint8_t,
                            uint8_t, uint8_t, uint8_t, uint8_t,
                            uint8_t, uint8_t, uint8_t, uint8_t,
                            uint8_t, uint8_t, uint8_t, uint8_t);

/* b[0] is b15, ..., b[15] is b0, in the order of the parameters */
static uint16_t ref(const uint8_t b[16])
{
   int r = 0;
   for (int i = 0; i < 16; i++)
      r |= b[i] << (15 - i);
   return r;
}

static unsigned total, bad;

static void one(const uint8_t b[16])
{
   uint32_t got = val_binaire(b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                              b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
   uint32_t want = ref(b);
   total++;
   if (got != want && bad++ < 3) {
      printf("FAIL val_binaire(");
      for (int i = 0; i < 16; i++)
         printf(i ? ", 0x%" PRIx32 : "0x%" PRIx32, (uint32_t)b[i]);
      printf(")\n    a0 = 0x%08" PRIx32 ", the C gives 0x%08" PRIx32 "\n", got, want);
   }
}

int main(void)
{
   uint8_t b[16];
   const uint8_t vals[] = { 0x80, 0xFF, 0x7F, 0x02 };
   for (unsigned v = 0; v < sizeof vals; v++)
      for (int pos = 0; pos < 16; pos++) {        /* one large byte at each place */
         for (int i = 0; i < 16; i++)
            b[i] = (i == pos) ? vals[v] : (i & 1);
         one(b);
      }
   srandom(0xB17);
   for (int k = 0; k < 200; k++) {                /* random bytes */
      for (int i = 0; i < 16; i++)
         b[i] = random() & 0xFF;
      one(b);
   }
   printf("val_binaire: %u/%u wrong\n", bad, total);
   printf(bad ? "SOME FAILED\n" : "ALL OK\n");
   return 0;
}
