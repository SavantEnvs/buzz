/* .bzz script -> compile (buzzparser, buzz_asm: what bzzc does) -> run on the VM (buzzvm_set_bcode/step: what
 * bzzrun does). Replaces the raw-bytecode bzzvm target: buzzvm_set_bcode() reads past the end of any bytecode
 * with no NOP after its string table (mayhem/known-findings/bzzvm), so the VM is reached with the bytecode
 * a real compiler emits instead. */
#include <buzz/buzzasm.h>
#include <buzz/buzzparser.h>
#include <buzz/buzzvm.h>
#include "tmpio.h"

/* Scripts may loop forever (`while(true)`): run a fixed number of instructions, like one controller step. */
#define MAX_STEPS 20000

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   char in[4096], basm[4096];
   if(tmpio_make(in, "bzz", data, size) != 0) return 0;
   if(tmpio_make(basm, "basm", (const uint8_t*)"", 0) != 0) { unlink(in); return 0; }
   char* argv[] = { "bzzparse", in, basm, NULL };
   int parsed = 0;
   buzzparser_t p = buzzparser_new(3, argv);
   if(p) {
      parsed = buzzparser_parse(p) == 1;
      buzzparser_destroy(&p);
   }
   unlink(in);
   if(!parsed) { unlink(basm); return -1; }
   uint8_t* bcode = NULL;
   uint32_t bsize = 0;
   buzzdebug_t dbg = NULL;
   int rc = buzz_asm(basm, &bcode, &bsize, &dbg);
   unlink(basm);
   if(rc != 0) return -1;
   buzzvm_t vm = buzzvm_new(1);
   if(buzzvm_set_bcode(vm, bcode, bsize) == BUZZVM_STATE_READY) {
      for(int i = 0; i < MAX_STEPS && buzzvm_step(vm) == BUZZVM_STATE_READY; ++i);
   }
   buzzvm_destroy(&vm);
   free(bcode);
   buzzdebug_destroy(&dbg);
   return 0;
}
