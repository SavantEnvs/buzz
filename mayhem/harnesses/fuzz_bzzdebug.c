/* .bdb debug-info file reader: buzzdebug_fromfile(), as bzzrun/bzzdeasm/the ARGoS plugin call it. */
#include <buzz/buzzdebug.h>
#include "tmpio.h"

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   char in[4096];
   if(tmpio_make(in, "bdb", data, size) != 0) return 0;
   buzzdebug_t dbg = buzzdebug_new();
   int rc = buzzdebug_fromfile(dbg, in);
   buzzdebug_destroy(&dbg);
   unlink(in);
   return rc ? 0 : -1;
}
