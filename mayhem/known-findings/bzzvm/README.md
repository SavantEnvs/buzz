buzzvm_set_bcode() (src/buzz/buzzvm.c:682) loops `while(vm->bcode[vm->pc] != BUZZVM_INSTR_NOP)` with no bound on
`pc`. Any bytecode whose string table ends at the end of the buffer (e.g. `ff 01`, the string count 0x01ff and
no strings) makes it read one byte past the buffer: ASan heap-buffer-overflow. bzzrun feeds .bo files to it
the same way, so the harness is honest; random mutations of valid bytecode hit it within a few hundred execs and
the Mayhem sanity check (`-runs=5`) failed. `crash-2bytes` is the smallest input.
