/* Helpers for the Buzz file-name based entry points: stage the fuzz input in a temp file. */
#ifndef BUZZ_HARNESS_TMPIO_H
#define BUZZ_HARNESS_TMPIO_H
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* Writes data to a fresh file under $TMPDIR (default /tmp); path must hold 4096 bytes. 0 on success. */
static int tmpio_make(char* path, const char* tag, const uint8_t* data, size_t size) {
   const char* dir = getenv("TMPDIR");
   if(!dir || !*dir) dir = "/tmp";
   snprintf(path, 4096, "%s/buzz-%s-XXXXXX", dir, tag);
   int fd = mkstemp(path);
   if(fd < 0) return -1;
   size_t tot = 0;
   while(tot < size) {
      ssize_t w = write(fd, data + tot, size - tot);
      if(w <= 0) { close(fd); unlink(path); return -1; }
      tot += (size_t)w;
   }
   close(fd);
   return 0;
}
#endif
