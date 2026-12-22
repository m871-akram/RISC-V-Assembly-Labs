/* Edge cases and random arrays for an in-place sort of int32_t values,
       void SORT(int32_t tab[], uint32_t taille);
   each result compared with qsort. checks/run.sh builds it with
   -DSORT=tri_min (tp3), or tri_nain, tri_nain_opt, tri_nain_superopt (tp4).
   A guard word on each side of the array catches writes outside it.
   Sizes start at 1: with taille = 0 the C versions themselves loop on
   taille - 1 = 0xFFFFFFFF. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <inttypes.h>

#ifndef SORT
#error "build with -DSORT=<function name>"
#endif
#define STR_(s) #s
#define STR(s) STR_(s)

extern void SORT(int32_t tab[], uint32_t taille);

#define NMAX 64
#define GUARD 0x5A5A5A5A

static int32_t buf[NMAX + 2], ref[NMAX], in[NMAX];
static unsigned total_bad;

static int cmp(const void *a, const void *b)
{
   int32_t x = *(const int32_t *)a, y = *(const int32_t *)b;
   return (x > y) - (x < y);
}

static void show(const char *label, const int32_t *t, uint32_t n)
{
   printf("    %s:", label);
   for (uint32_t i = 0; i < n && i < 24; i++)
      printf(" %" PRId32, t[i]);
   printf(n > 24 ? " ...\n" : "\n");
}

/* Sorts a copy of in[0..n), compares with qsort; prints the first two
   failures of a group in full. */
static void one(const char *group, unsigned k, const int32_t *src, uint32_t n, unsigned *bad)
{
   int32_t *t = buf + 1;
   buf[0] = GUARD;
   t[n] = GUARD;
   memcpy(t, src, n * sizeof *t);
   memcpy(ref, src, n * sizeof *ref);
   qsort(ref, n, sizeof *ref, cmp);
   SORT(t, n);
   int outside = buf[0] != GUARD || t[n] != GUARD;
   if (!outside && memcmp(t, ref, n * sizeof *t) == 0)
      return;
   if (++*bad <= 2) {
      printf("FAIL %s #%u (n = %" PRIu32 ")%s\n", group, k, n, outside ? ": wrote outside the array" : "");
      show("input   ", src, n);
      show("got     ", t, n);
      show("expected", ref, n);
   }
}

static void end_group(const char *group, unsigned bad, unsigned count)
{
   printf("%s: %u/%u wrong\n", group, bad, count);
   total_bad += bad;
}

#define CASE(...)                                      \
   do {                                                \
      static const int32_t c_[] = { __VA_ARGS__ };     \
      one(g, ++k, c_, sizeof c_ / sizeof c_[0], &bad); \
   } while (0)

static void edge_cases(void)
{
   const char *g = "edge";
   unsigned bad = 0, k = 0;
   printf("group %s\n", g);
   CASE(42);
   CASE(1, 2);
   CASE(2, 1);
   CASE(7, 7);
   CASE(1, 2, 3);
   CASE(1, 3, 2);
   CASE(2, 1, 3);
   CASE(2, 3, 1);
   CASE(3, 1, 2);
   CASE(3, 2, 1);
   CASE(3, 2, 1, 0);
   CASE(5, 1, 4, 2, 3);
   CASE(10, 0, 9, 8, 7, 6, 5, 4, 3, 2, 1);
   CASE(4, 4, 4, 4, 4, 4, 4, 4, 4, 4);
   CASE(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20);
   CASE(20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1);
   CASE(INT32_MAX, 0, INT32_MIN, 1, INT32_MIN, INT32_MAX, 0);
   CASE(0, 5, 0, 3, 0, 1, 0);
   end_group(g, bad, k);
}

/* Same generator, size and value range as tp3/tri_min.c, one seed per case. */
static void random_tri_min_style(void)
{
   const char *g = "random (tri_min.c's generator, seeds 1-200)";
   unsigned bad = 0, k;
   printf("group %s\n", g);
   for (k = 1; k <= 200; k++) {
      srandom(k);
      for (uint32_t i = 0; i < 23; i++)
         in[i] = (random() % 666) - 333;
      one(g, k, in, 23, &bad);
   }
   end_group(g, bad, k - 1);
}

/* Random sizes 1-64; half the arrays use the whole int32 range, half a
   tiny range so there are many duplicates. */
static void random_sizes(void)
{
   const char *g = "random sizes 1-64";
   unsigned bad = 0, k;
   printf("group %s\n", g);
   srandom(0xCE9);
   for (k = 1; k <= 100; k++) {
      uint32_t n = 1 + random() % NMAX;
      for (uint32_t i = 0; i < n; i++)
         in[i] = k & 1 ? (int32_t)((uint32_t)random() ^ ((uint32_t)random() << 1)) : (random() % 5) - 2;
      one(g, k, in, n, &bad);
   }
   end_group(g, bad, k - 1);
}

static void all_negative(void)
{
   const char *g = "all negative";
   unsigned bad = 0, k = 0;
   printf("group %s\n", g);
   CASE(-1, -2);
   CASE(-5, -3, -9, -1);
   CASE(-333, -1, -200, -2, -100);
   end_group(g, bad, k);
}

int main(void)
{
   printf("checking " STR(SORT) "\n");
   edge_cases();
   random_tri_min_style();
   random_sizes();
   all_negative();
   printf(total_bad ? "SOME FAILED\n" : "ALL OK\n");
   return 0;
}
