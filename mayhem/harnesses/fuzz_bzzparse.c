/* .bzz script -> .basm, through buzzparser_new/parse/destroy exactly as bzzparse.c calls them. */
#include <buzz/buzzparser.h>
#include "tmpio.h"

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   char in[4096], out[4096];
   if(tmpio_make(in, "bzz", data, size) != 0) return 0;
   if(tmpio_make(out, "basm", (const uint8_t*)"", 0) != 0) { unlink(in); return 0; }
   char* argv[] = { "bzzparse", in, out, NULL };
   int rc = -1;
   buzzparser_t p = buzzparser_new(3, argv);
   if(p) {
      rc = buzzparser_parse(p) == 1 ? 0 : -1;
      buzzparser_destroy(&p);
   }
   unlink(in);
   unlink(out);
   return rc;
}
