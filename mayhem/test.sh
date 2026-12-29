#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Known-answer tests: each mayhem/tests/<name>.bzz goes through the real toolchain built by build.sh
# (bzzparse -> bzzasm -> bzzdeasm / bzzrun, NORMAL flags in test-build/) and the script's log() output
# must equal mayhem/tests/<name>.expected exactly.
T="$SRC/test-build"
for tool in bzzparse bzzasm bzzdeasm bzzrun; do
  [ -x "$T/$tool" ] || { echo "missing $T/$tool (build.sh should have built it)" >&2; emit_ctrf "buzz-known-answer" 0 1; exit 1; }
done
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
passed=0 failed=0
ok()   { passed=$((passed + 1)); echo "PASS $1"; }
fail() { failed=$((failed + 1)); echo "FAIL $1" >&2; }

for exp in "$SRC"/mayhem/tests/*.expected; do
  n="$(basename "$exp" .expected)"
  if "$T/bzzparse" "$SRC/mayhem/tests/$n.bzz" "$W/$n.basm" 2>"$W/$n.err" \
     && "$T/bzzasm" "$W/$n.basm" "$W/$n.bo" "$W/$n.bdb" 2>>"$W/$n.err" \
     && "$T/bzzrun" "$W/$n.bo" "$W/$n.bdb" > "$W/$n.out" 2>>"$W/$n.err" \
     && grep -v 'execution terminated correctly' "$W/$n.out" | sed '/^$/d' | diff -u "$exp" - ; then
    ok "run $n"
  else
    cat "$W/$n.err" >&2; fail "run $n"
  fi
  # the disassembler must show the script's own string constants and be deterministic
  if "$T/bzzdeasm" "$W/$n.bo" "$W/$n.bdb" "$W/$n.dis" 2>/dev/null && [ -s "$W/$n.dis" ] \
     && grep -q "^'log\$" "$W/$n.dis" && grep -q "$(printf '^[0-9]*:\tcallc')" "$W/$n.dis"; then
    ok "deasm $n"
  else
    fail "deasm $n"
  fi
done

# the first deasm line count of control.bzz is stable: 11 string constants are listed before the code
if [ "$(sed -n '1p' "$W/control.dis" 2>/dev/null)" = "!11" ]; then ok "deasm string count"; else fail "deasm string count"; fi

# a syntax error must be rejected, a missing script too
printf 'var x = = 3\n' > "$W/bad.bzz"
if "$T/bzzparse" "$W/bad.bzz" "$W/bad.basm" 2>/dev/null; then fail "reject syntax error"; else ok "reject syntax error"; fi

# Upstream's own googletest suite (src/testing/unittest/buzztype_test.cpp, built by build.sh): every test
# case must pass; the count of passing cases is asserted so a no-op program can't satisfy it.
# Two upstream cases fail on unmodified upstream (also at -O0) and are excluded: BuzzObjCompare.String expects
# float -9.0 == "-9.0" (buzzobj_cmp returns 1) and BuzzObjCompare.IncompatibleTypes expects a death for
# userdata-vs-nil that buzzobj_cmp does not produce (the test's own comment says it "does not cause a crash").
if [ -x "$T/buzztype_test" ]; then
  "$T/buzztype_test" --gtest_color=no --gtest_filter=-BuzzObjCompare.String:BuzzObjCompare.IncompatibleTypes > "$W/gtest.out" 2>&1; rc=$?
  gp="$(sed -n 's/^\[  PASSED  \] \([0-9]*\) test.*/\1/p' "$W/gtest.out" | tail -n1)"
  if [ "$rc" -eq 0 ] && [ "${gp:-0}" -ge 13 ]; then
    for _ in $(seq "$gp"); do passed=$((passed + 1)); done; echo "PASS buzztype_test ($gp googletest cases)"
  else
    cat "$W/gtest.out" >&2; fail "buzztype_test (rc=$rc, passed=${gp:-0})"
  fi
else
  echo "missing $T/buzztype_test (build.sh should have built it)" >&2; fail "buzztype_test missing"
fi

emit_ctrf "buzz-known-answer" "$passed" "$failed"
