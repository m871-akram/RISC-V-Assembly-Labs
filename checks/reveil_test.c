/* reveil(delta) against a fake timer whose value the test chooses.

   checks/run.sh assembles a copy of tp5's fct_timer*.s with a cep_platform.h
   that moves the CLINT timer registers to plain RAM at FAKE_BASE, and runs
   this program under gdb (checks/reveil.gdb). A read watchpoint advances the
   fake mtime by one tick after each of reveil()'s reads, as a real timer does
   between two loads; a write watchpoint counts the stores that leave
   mtimecmp at or below mtime. A case can then put the moment the timer's low
   word wraps between any two of reveil()'s reads; on the board that moment
   comes once every 429 s, which is why no ordinary run ever shows it.

   reveil() must leave mtimecmp = (mtime at one of its reads) + delta, and
   never leave mtimecmp <= mtime on the way: the interrupt would fire at once.
   Every case starts with mtimecmp = 0, an alarm that already went off, the
   state reveil() finds when the timer handler calls it. Needs -m 1M. */
#include <stdio.h>
#include <inttypes.h>

#define FAKE_BASE 0x80000u
static volatile uint64_t *const fake_time = (volatile uint64_t *)(FAKE_BASE + 0xbff8);
static volatile uint64_t *const fake_cmp = (volatile uint64_t *)(FAKE_BASE + 0x4000);

volatile uint32_t timer_reads;             /* counted by reveil.gdb */
volatile uint32_t early_stores;            /* counted by reveil.gdb */
volatile uint32_t gdb_attached = 0xDEAD;   /* set to 1 by reveil.gdb */

extern void reveil(uint32_t delta_t);

/* Referenced by the rest of fct_timer*.s, which this test never runs. */
void mon_vecteur_horloge(void) {}
void incremente(void) {}
void decremente(void) {}
void bulle(void) {}

static unsigned failures;

static void show(const char *label, uint64_t v)
{
   printf(" %s=%08" PRIx32 "_%08" PRIx32, label, (uint32_t)(v >> 32), (uint32_t)v);
}

/* what is a printf format; k fills its %u if it has one. */
static void one(const char *what, unsigned k, uint64_t start, uint32_t delta)
{
   *fake_cmp = 0;
   *fake_time = start;
   early_stores = 0;
   timer_reads = 0;
   reveil(delta);
   /* read i (from 0) saw start + i; the test never reads the fake mtime
      itself, so that its own reads cannot be torn */
   uint32_t reads = timer_reads;
   uint64_t cmp = *fake_cmp;
   int ok = reads > 0 && early_stores == 0 && cmp >= start + delta && cmp <= start + reads - 1 + delta;
   printf(ok ? "ok   " : "FAIL ");
   printf(what, k);
   printf(":");
   show("mtime", start);
   show("mtimecmp", cmp);
   if (reads == 0)
      printf(" (reveil never read the timer)");
   else if (early_stores)
      printf(" (mtimecmp <= mtime after %" PRIu32 " store(s): the interrupt fires at once)", early_stores);
   else if (!ok)
      printf(" (expected mtime at a read + %" PRIu32 ")", delta);
   printf("\n");
   failures += !ok;
}

int main(void)
{
   const uint32_t second = 10000000;      /* TICK_ALARM in timer.c: 1 s at 10 MHz */
   if (gdb_attached != 1) {
      printf("reveil_test must run under gdb (checks/reveil.gdb)\n");
      return 1;
   }
   one("plain", 0, 0x0000000300001000ull, second);
   one("delta carries into the high word", 0, 0x00000003FFFFFF00ull, 0x1000);
   for (unsigned k = 0; k < 4; k++)
      one("low word wraps after read %u", k + 1, 0x00000004FFFFFFFFull - k, second);
   printf(failures ? "SOME FAILED\n" : "ALL OK\n");
   return 0;
}
