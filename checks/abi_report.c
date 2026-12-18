/* Called by the ABIWRAP wrappers (abi_wrap.inc) when a function returned
   with a callee-saved register or sp changed. */
#include <stdio.h>
#include <inttypes.h>

void abi_report(const char *name, uint32_t mask)
{
   printf("[ABI] %s changed:", name);
   for (int i = 0; i < 12; i++)
      if (mask & (1u << i))
         printf(" s%d", i);
   if (mask & 0x1000)
      printf(" sp");
   printf("\n");
}
