/* decoupe_liste against its C version (tp3/fct_decoupe_liste.s, header
   comment) on lists with negative values, which the lab's test never has.
   In C, % truncates toward zero: -3 % 2 is -1, so "l->val % 2 == 1" is false
   for a negative odd value, which goes to l2 with the even ones. A parity
   test on the low bit alone puts it in l1. */
#include <stdio.h>
#include <stdlib.h>
#include <inttypes.h>

struct cellule_t {
   int32_t val;
   struct cellule_t *suiv;
};

extern struct cellule_t *decoupe_liste(struct cellule_t *l, struct cellule_t **l1,
                                       struct cellule_t **l2);

static struct cellule_t *ref(struct cellule_t *l, struct cellule_t **l1, struct cellule_t **l2)
{
   struct cellule_t fictif1, fictif2;
   *l1 = &fictif1;
   *l2 = &fictif2;
   while (l != NULL) {
      if (l->val % 2 == 1) {
         (*l1)->suiv = l;
         *l1 = l;
      } else {
         (*l2)->suiv = l;
         *l2 = l;
      }
      l = l->suiv;
   }
   (*l1)->suiv = NULL;
   (*l2)->suiv = NULL;
   *l1 = fictif1.suiv;
   *l2 = fictif2.suiv;
   return l;
}

#define N 40
static struct cellule_t cells[N];

static struct cellule_t *build(const int32_t *v, int n)
{
   for (int i = 0; i < n; i++) {
      cells[i].val = v[i];
      cells[i].suiv = i + 1 < n ? &cells[i + 1] : NULL;
   }
   return n ? &cells[0] : NULL;
}

/* c's cells are, in order, cells[idx[0]], ..., cells[idx[n-1]], then NULL */
static int matches(struct cellule_t *c, const int *idx, int n)
{
   for (int i = 0; i < n; i++, c = c->suiv)
      if (c != &cells[idx[i]])
         return 0;
   return c == NULL;
}

static void show(const char *name, struct cellule_t *l)
{
   printf("    %s:", name);
   for (int i = 0; l && i <= N; l = l->suiv, i++)    /* bounded: l may loop */
      printf(" %" PRId32, l->val);
   printf("\n");
}

static unsigned total, bad;

static void one(const int32_t *v, int n)
{
   struct cellule_t *a1, *a2, *r1, *r2, *ra, *rr;
   int odd[N], even[N], no = 0, ne = 0;
   /* the C version first; it relinks the cells, so note where each went */
   rr = ref(build(v, n), &r1, &r2);
   for (struct cellule_t *c = r1; c; c = c->suiv)
      odd[no++] = c - cells;
   for (struct cellule_t *c = r2; c; c = c->suiv)
      even[ne++] = c - cells;
   /* then the assembly, on the same list built again */
   ra = decoupe_liste(build(v, n), &a1, &a2);
   total++;
   if ((ra != rr || !matches(a1, odd, no) || !matches(a2, even, ne)) && bad++ < 2) {
      printf("FAIL decoupe_liste on");
      for (int i = 0; i < n; i++)
         printf(" %" PRId32, v[i]);
      printf("\n");
      show("got l1", a1);
      show("got l2", a2);
      printf("    the C gives l1:");
      for (int i = 0; i < no; i++)
         printf(" %" PRId32, v[odd[i]]);
      printf(", l2:");
      for (int i = 0; i < ne; i++)
         printf(" %" PRId32, v[even[i]]);
      printf("\n");
   }
}

int main(void)
{
   const int32_t mixed[] = { -3, -2, -1, 0, 1, 2, 3 };
   const int32_t negative[] = { -7, -4, -9, -11, -2 };
   const int32_t extremes[] = { INT32_MIN, INT32_MAX, INT32_MIN + 1, -1, 1 };
   int32_t v[N];
   one(mixed, 7);
   one(negative, 5);
   one(extremes, 5);
   one(v, 0);                                     /* empty list */
   srandom(0xDEC);
   for (int k = 0; k < 100; k++) {
      int n = 1 + random() % N;
      for (int i = 0; i < n; i++)
         v[i] = random() % 101 - 50;
      one(v, n);
   }
   printf("decoupe_liste: %u/%u wrong\n", bad, total);
   printf(bad ? "SOME FAILED\n" : "ALL OK\n");
   return 0;
}
