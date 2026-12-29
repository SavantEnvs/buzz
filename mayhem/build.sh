#!/usr/bin/env bash
#
# mayhem/build.sh — Buzz (swarm-robotics scripting language), built without CMake: upstream's CMake
# build fetches googletest at configure time (network) and only the C library + CLI tools are needed.
# The sources compiled are exactly those of src/buzz/CMakeLists.txt (libbuzz, libbuzzdbg, bzzlex/parser).
#
#  fuzz-build/   libbuzz.a with $SANITIZER_FLAGS + SanCov, the CLI tools, and the generated msg_vm bytecode
#  /mayhem/<t>, /mayhem/<t>-standalone   the libFuzzer harness and its run-once reproducer, per target
#  test-build/   the CLI tools with NORMAL flags (no sanitizers), run by mayhem/test.sh
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC LIB_FUZZING_ENGINE COVERAGE_FLAGS

cd "$SRC"
B="$SRC/src/buzz"
LIB_SRCS="buzzdarray buzzdict buzzset buzztype buzzheap buzzmsg buzzinmsg buzzoutmsg buzzvstig buzzswarm
          buzzneighbors buzzstrman buzzmath buzzio buzzstring buzzvm buzzasm buzzdebug buzzlex buzzparser"
CFLAGS_COMMON="-std=c99 -D_GNU_SOURCE -I$SRC/src -w"

# build_lib <outdir> <flags...>: static libbuzz.a from LIB_SRCS
build_lib() {
  local out="$1"; shift
  mkdir -p "$out/obj"
  local objs=""
  for s in $LIB_SRCS; do
    # buzzasm.c's disassembler reads int32/float operands at unaligned offsets of the bytecode (benign on
    # x86/arm64; the VM itself uses memcpy): the one UBSan check relaxed, on this file only.
    local relax=""; [ "$s" = buzzasm ] && relax="-fno-sanitize=alignment"
    $CC $CFLAGS_COMMON "$@" $relax -c "$B/$s.c" -o "$out/obj/$s.o"
    objs="$objs $out/obj/$s.o"
  done
  rm -f "$out/libbuzz.a"
  ar rcs "$out/libbuzz.a" $objs
}

# build_tools <outdir> <flags...>: bzzparse bzzasm bzzdeasm bzzrun linked to <outdir>/libbuzz.a
build_tools() {
  local out="$1"; shift
  $CC $CFLAGS_COMMON "$@" "$B/buzzparse.c" $LSAN_OFF "$out/libbuzz.a" -lm -o "$out/bzzparse"
  $CC $CFLAGS_COMMON "$@" "$B/buzzasm_main.c" $LSAN_OFF "$out/libbuzz.a" -lm -o "$out/bzzasm"
  $CC $CFLAGS_COMMON "$@" "$B/buzzdeasm_main.c" $LSAN_OFF "$out/libbuzz.a" -lm -o "$out/bzzdeasm"
  $CC $CFLAGS_COMMON "$@" "$B/buzzrun.c" $LSAN_OFF "$out/libbuzz.a" -lm -o "$out/bzzrun"
}

# 1) Sanitized library (fuzzed code instrumented: ASan+UBSan halting, SanCov, DWARF<=3)
FUZZ_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -O1 -fsanitize=fuzzer-no-link"
mkdir -p "$SRC/fuzz-build/gen"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.c -o "$SRC/fuzz-build/gen/lsan_off.o"
build_lib "$SRC/fuzz-build" $FUZZ_FLAGS
LSAN_OFF="$SRC/fuzz-build/gen/lsan_off.o"
build_tools "$SRC/fuzz-build" $FUZZ_FLAGS

# 2) Bytecode of mayhem/harnesses/msg_vm.bzz, embedded in the fuzz_bzzmsg harness
G="$SRC/fuzz-build/gen"
mkdir -p "$G"
"$SRC/fuzz-build/bzzparse" mayhem/harnesses/msg_vm.bzz "$G/msg_vm.basm"
"$SRC/fuzz-build/bzzasm" "$G/msg_vm.basm" "$G/msg_vm.bo" "$G/msg_vm.bdb"
{
  echo "static const unsigned char msg_vm_bcode[] = {"
  od -An -v -tx1 "$G/msg_vm.bo" | sed 's/ \([0-9a-f][0-9a-f]\)/0x\1,/g'
  echo "};"
  echo "static const unsigned int msg_vm_bcode_len = sizeof(msg_vm_bcode);"
} > "$G/msg_vm_bcode.h"

# 3) Harnesses: libFuzzer binary + standalone reproducer each
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$G/standalone_main.o"
for t in bzzasm bzzparse bzzasmdeasm bzzdebug bzzscript bzzmsg; do
  h="mayhem/harnesses/fuzz_$t.c"
  $CC $CFLAGS_COMMON -I"$G" $FUZZ_FLAGS $LIB_FUZZING_ENGINE "$h" "$G/lsan_off.o" "$SRC/fuzz-build/libbuzz.a" -lm -o "$SRC/$t"
  $CC $CFLAGS_COMMON -I"$G" $SANITIZER_FLAGS $DEBUG_FLAGS -O1 "$h" "$G/standalone_main.o" "$G/lsan_off.o" "$SRC/fuzz-build/libbuzz.a" -lm -o "$SRC/$t-standalone"
done

# 4) Test tools, NORMAL flags (independent of the sanitized build)
build_lib "$SRC/test-build" -O1 $COVERAGE_FLAGS
LSAN_OFF=""
build_tools "$SRC/test-build" -O1 $COVERAGE_FLAGS

# 5) Upstream's googletest suite (src/testing/unittest/buzztype_test.cpp), NORMAL flags. The test #includes
# buzztype.c itself, so it links every libbuzz object except buzztype.o. googletest comes from the image
# cache (Dockerfile); upstream's CMake would FetchContent it, which needs the network.
GT="$(ls -d /opt/toolchains/deps/googletest-* | head -n1)"
${CXX:-clang++} -std=c++14 -D_GNU_SOURCE -I"$SRC/src" -I"$GT/include" -w -O1 -g -gdwarf-3 $COVERAGE_FLAGS \
  -x c++ src/testing/unittest/buzztype_test.cpp -x none \
  $(ls "$SRC"/test-build/obj/*.o | grep -v '/buzztype\.o$') \
  "$GT/lib/libgtest_main.a" "$GT/lib/libgtest.a" -lm -pthread -o "$SRC/test-build/buzztype_test"
