/* bytecode -> disassembly, through buzz_deasm() (what bzzdeasm calls). The input is the .bo file. */
#include <buzz/buzzasm.h>
#include "tmpio.h"

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   char out[4096];
   if(size < sizeof(uint16_t)) return -1;  /* buzz_deasm() starts by reading the uint16 string count */
   if(tmpio_make(out, "deasm", (const uint8_t*)"", 0) != 0) return 0;
   /* exact-size heap copy so ASan sees reads past the end of the bytecode */
   uint8_t* bcode = (uint8_t*)malloc(size);
   memcpy(bcode, data, size);
   buzzdebug_t dbg = buzzdebug_new();
   int rc = buzz_deasm(bcode, (uint32_t)size, dbg, out);
   buzzdebug_destroy(&dbg);
   free(bcode);
   unlink(out);
   return rc == 0 ? 0 : -1;
}
