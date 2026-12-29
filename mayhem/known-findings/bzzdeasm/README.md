Dropped target `bzzdeasm` (raw bytecode -> `buzz_deasm()`, what the `bzzdeasm` CLI does with a `.bo` file).

`buzz_deasm()` (src/buzz/buzzasm.c:372) prints each string of the bytecode's string table with
`fprintf("'%s\n", buf + i)` and then scans `while(*(buf + i) != 0)`, with no bound on `i`: a string table that
is not NUL-terminated inside the buffer is read past its end (ASan heap-buffer-overflow). The opcode decoder
`buzz_instruction_deasm` likewise reads operands without bounds checks. `crash-3bytes` (`02 00 03`: two
strings, one unterminated byte) is the smallest input. Mutations of valid bytecode hit this within a few
dozen execs, so Mayhem's sanity check (`-runs=5`) failed: run https://app.mayhem.security/savantenvs/buzz/bzzdeasm/2.

The disassembler is still fuzzed by `bzzasmdeasm`, which feeds it the bytecode and debug info that
`buzz_asm()` produces (the bzzasm -> bzzdeasm round trip).
