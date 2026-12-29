/* .basm assembly -> bytecode + debug info, through the library's own buzz_asm() (what bzzasm calls). */
#include <buzz/buzzasm.h>
#include "tmpio.h"

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   char in[4096];
   if(tmpio_make(in, "asm", data, size) != 0) return 0;
   uint8_t* bcode = NULL;
   uint32_t bsize = 0;
   buzzdebug_t dbg = NULL;
   int rc = buzz_asm(in, &bcode, &bsize, &dbg);
   unlink(in);
   if(rc != 0) return -1;
   free(bcode);
   buzzdebug_destroy(&dbg);
   return 0;
}
