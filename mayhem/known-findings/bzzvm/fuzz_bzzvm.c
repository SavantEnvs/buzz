/* Bytecode loader + interpreter, as bzzrun drives it: buzzvm_new, buzzvm_set_bcode, buzzvm_step loop. */
#include <stdlib.h>
#include <string.h>
#include <buzz/buzzvm.h>

/* The VM can legitimately loop forever (`while(true)` in a script), so a hang is not a defect here:
 * run a fixed number of instructions, like one controller step. Counted, not timed. */
#define MAX_STEPS 20000

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   if(size < sizeof(uint16_t)) return -1;  /* buzzvm_set_bcode() starts by reading the uint16 string count */
   uint8_t* bcode = (uint8_t*)malloc(size);
   memcpy(bcode, data, size);
   buzzvm_t vm = buzzvm_new(1);
   if(buzzvm_set_bcode(vm, bcode, (uint32_t)size) == BUZZVM_STATE_READY) {
      for(int i = 0; i < MAX_STEPS && buzzvm_step(vm) == BUZZVM_STATE_READY; ++i);
   }
   buzzvm_destroy(&vm);
   free(bcode);
   return 0;
}
