/* .basm assembly -> bytecode + debug info -> disassembly: the bzzasm then bzzdeasm round trip a real
 * user runs. buzz_asm() builds the bytecode and debug info that buzz_deasm() consumes, so the
 * disassembler is reached with the state its real caller produces. (Feeding buzz_deasm() raw bytes, the
 * old bzzdeasm target, crashes on nearly every input: buzz_instruction_deasm has no bounds checks.) */
#include <buzz/buzzasm.h>
#include "tmpio.h"

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   char in[4096], out[4096];
   if(tmpio_make(in, "asmdeasm-in", data, size) != 0) return 0;
   uint8_t* bcode = NULL;
   uint32_t bsize = 0;
   buzzdebug_t dbg = NULL;
   int rc = buzz_asm(in, &bcode, &bsize, &dbg);
   unlink(in);
   if(rc != 0) return -1;
   if(tmpio_make(out, "asmdeasm-out", (const uint8_t*)"", 0) == 0) {
      buzz_deasm(bcode, bsize, dbg, out);
      unlink(out);
   }
   free(bcode);
   buzzdebug_destroy(&dbg);
   return 0;
}
