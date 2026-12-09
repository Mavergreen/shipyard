#!/bin/sh
# platform: host-agnostic
#   usage: sh tests/run-repo-tests-cache-test.sh
#          Runs scripts/run-repo-tests.sh against a scratch repo, twice or more per case, and checks
#          CACHED (a test whose "# inputs:" key already passed in full is not run again), the
#          SHIPYARD_TEST_DEPTH every test sees, and the run-scoped SHIPYARD_CACHE_ROOT in CI.
# spec: scripts/run-repo-tests.sh header (CACHED, SHIPYARD_TEST_DEPTH, CI) -- a skipped run of an
#       unchanged test is only honest when the pass it stands for was a full one, on these inputs.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/run-repo-tests.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/run-repo-tests-cache-test.XXXXXX")"
trap 'chmod -R u+w "$work" 2>/dev/null; rm -rf "$work"' EXIT
cd "$work"
fail() { echo "FAIL: $*"; exit 1; }

# spec: tests/run-repo-tests-cache-test.sh usage -- the caller's own switches would change
#       every case, so none leaks in.
unset CI SHIPYARD_NO_CACHE SHIPYARD_TEST_DEPTH SHIPYARD_FIXTURE_HONESTY INPUT_KEY_LIB
SHIPYARD_CACHE_ROOT="$work/cache"; SHIPYARD_REPO_NAME=rrt-cache-test; MAVERICKS_TEST_JOBS=2
export SHIPYARD_CACHE_ROOT SHIPYARD_REPO_NAME MAVERICKS_TEST_JOBS

fresh() {
  chmod -R u+w tests cache 2>/dev/null || :
  rm -rf tests cache runs depth root a.txt
  mkdir tests; : > runs; echo one > a.txt
}
# spec: tests/run-repo-tests-cache-test.sh usage -- mk FILE INPUTS EXIT: a test whose body
#       appends a line to runs and the depth it sees to depth, then exits EXIT; INPUTS empty
#       means no "# inputs:" line at all.
mk() {
  {
    printf '#!/bin/sh\n# platform: host-agnostic\n'
    [ -z "$2" ] || printf '# inputs: %s\n' "$2"
    printf 'echo x >> runs\nprintf "%%s\\n" "${SHIPYARD_TEST_DEPTH-unset}" >> depth\n'
    printf 'printf "%%s\\n" "${SHIPYARD_CACHE_ROOT-unset}" > root\nexit %s\n' "$3"
  } > "tests/$1"
}
rrt() { rc=0; out="$(sh "$S" "$@" 2>&1)" || rc=$?; }
runs() { wc -l < runs | tr -d ' '; }
has() { printf '%s\n' "$out" | grep -q "$1"; }
summary='run-repo-tests: 1 CACHED (inputs unchanged since a full pass; SHIPYARD_NO_CACHE=1 runs them)'

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "cached-second-run, summary".
fresh; mk t.sh a.txt 0
rrt; [ "$rc" -eq 0 ] || fail "cached-second-run: run 1 exited $rc: $out"
has '^PASS tests/t.sh' || fail "cached-second-run: run 1 is not a PASS: $out"
printf '%s\n' "$out" | grep -q CACHED && fail "summary: run 1 cached nothing, yet says CACHED: $out"
rrt; [ "$rc" -eq 0 ] || fail "cached-second-run: run 2 exited $rc: $out"
has '^CACHED tests/t.sh (key [0-9a-f]\{12\})$' || fail "cached-second-run: run 2 is not CACHED with a 12-hex key: $out"
has '^PASS tests/t.sh' && fail "cached-second-run: CACHED is not PASS: $out"
has '^SKIP tests/t.sh' && fail "cached-second-run: CACHED is not SKIP: $out"
[ "$(runs)" -eq 1 ] || fail "cached-second-run: the body ran $(runs) times, not once"
printf '%s\n' "$out" | grep -qxF "$summary" || fail "summary: run 2 lacks '$summary': $out"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "rerun-on-change".
echo two > a.txt
rrt; [ "$rc" -eq 0 ] || fail "rerun-on-change: exited $rc: $out"
has '^PASS tests/t.sh' || fail "rerun-on-change: a changed input must run the test: $out"
[ "$(runs)" -eq 2 ] || fail "rerun-on-change: the body ran $(runs) times, not twice"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "no-inputs-never-cached".
fresh; mk t.sh '' 0
rrt; has '^PASS tests/t.sh' || fail "no-inputs-never-cached: run 1: $out"
rrt; has '^PASS tests/t.sh' || fail "no-inputs-never-cached: a test with no '# inputs:' must run every time: $out"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "fail-not-recorded".
fresh; mk t.sh a.txt 1
rrt; [ "$rc" -ne 0 ] || fail "fail-not-recorded: run 1 passed: $out"
rrt; [ "$rc" -ne 0 ] || fail "fail-not-recorded: run 2 passed: $out"
has '^FAIL tests/t.sh' || fail "fail-not-recorded: run 2 must fail again, not be CACHED: $out"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "skip-not-recorded".
fresh; mk t.sh a.txt 77
rrt; has '^SKIP tests/t.sh' || fail "skip-not-recorded: run 1: $out"
rrt; has '^SKIP tests/t.sh' || fail "skip-not-recorded: a skip is not a pass, so run 2 skips again: $out"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "subset-not-recorded".
fresh; mk t.sh a.txt 0
rc=0; out="$(SHIPYARD_TEST_DEPTH=subset sh "$S" 2>&1)" || rc=$?
[ "$rc" -eq 0 ] && has '^PASS tests/t.sh' || fail "subset-not-recorded: run 1: $out"
[ "$(cat depth)" = subset ] || fail "subset-not-recorded: the caller's depth was not passed on: $(cat depth)"
rrt; has '^PASS tests/t.sh' || fail "subset-not-recorded: a subset pass is not a full one, so run 2 runs: $out"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "ci-never".
fresh; mk t.sh a.txt 0
rc=0; out="$(CI=true sh "$S" 2>&1)" || rc=$?; has '^PASS tests/t.sh' || fail "ci-never: run 1: $out"
rc=0; out="$(CI=true sh "$S" 2>&1)" || rc=$?; has '^PASS tests/t.sh' || fail "ci-never: CI never reads a pass: $out"
[ "$(sort -u depth)" = subset ] || fail "ci-never: a test in CI must see SHIPYARD_TEST_DEPTH=subset, saw: $(cat depth)"
[ "$(cat root)" = "$work/cache" ] || fail "ci-never: a caller's SHIPYARD_CACHE_ROOT must be left alone, saw: $(cat root)"
rrt; has '^PASS tests/t.sh' || fail "ci-never: CI records no pass for a later local run: $out"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "ci-cache-root": fixtures shared within one CI run and removed with it, read-only entries included.
fresh
printf '#!/bin/sh\n# platform: host-agnostic\nprintf "%%s\\n" "$SHIPYARD_CACHE_ROOT" > root\nmkdir -p "$SHIPYARD_CACHE_ROOT/fixtures/r/k/out"\nchmod -R a-w "$SHIPYARD_CACHE_ROOT/fixtures/r/k"\n' > tests/t.sh
rc=0; out="$(unset SHIPYARD_CACHE_ROOT; CI=true sh "$S" 2>&1)" || rc=$?
[ "$rc" -eq 0 ] || fail "ci-cache-root: exited $rc: $out"
r="$(cat root)"
case "$r" in ''|"$work"/*|unset) fail "ci-cache-root: in CI the cache root must be the run's own, got '$r'" ;; esac
[ ! -e "$r" ] || { chmod -R u+w "$r"; rm -rf "$r"; fail "ci-cache-root: $r outlived the run"; }

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "no-cache".
fresh; mk t.sh a.txt 0
rrt; has '^PASS tests/t.sh' || fail "no-cache: run 1: $out"
rc=0; out="$(SHIPYARD_NO_CACHE=1 sh "$S" 2>&1)" || rc=$?
has '^PASS tests/t.sh' || fail "no-cache: SHIPYARD_NO_CACHE=1 must run the test: $out"
[ "$(runs)" -eq 2 ] || fail "no-cache: the body ran $(runs) times, not twice"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "strict-host".
fresh; mk t.sh a.txt 0
rrt --strict-host; [ "$rc" -eq 0 ] || fail "strict-host: run 1 exited $rc: $out"
rrt --strict-host; [ "$rc" -eq 0 ] || fail "strict-host: a CACHED host-agnostic test must be accepted, exit $rc: $out"
has '^CACHED tests/t.sh' || fail "strict-host: run 2 is not CACHED: $out"
has ' 1 host-agnostic suites run' || fail "strict-host: a CACHED host-agnostic test counts as run: $out"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "no-key-said": a test that declares inputs
#       but gets no key runs, and its result line says why, so the declaration gets fixed.
fresh; mk t.sh 'nope/*' 0; mk n.sh '' 0
rrt; [ "$rc" -eq 0 ] || fail "no-key-said: exited $rc: $out"
line="$(printf '%s\n' "$out" | grep '^PASS tests/t.sh')" || fail "no-key-said: no PASS line: $out"
case "$line" in *" (no input key: no file matches nope/*)") ;; *) fail "no-key-said: the PASS line lacks the reason: '$line'" ;; esac
printf '%s\n' "$out" | grep '^PASS tests/n.sh' | grep -q 'no input key' && fail "no-key-said: a test with no '# inputs:' has nothing to say: $out"
fresh; mk t.sh 'nope/*' 1
rrt; line="$(printf '%s\n' "$out" | grep '^FAIL tests/t.sh')" || fail "no-key-said: no FAIL line: $out"
case "$line" in *" (no input key: no file matches nope/*)") ;; *) fail "no-key-said: the FAIL line lacks the reason: '$line'" ;; esac

# spec: scripts/run-repo-tests.sh header (INPUT_KEY_LIB) -- case "ctest-lib": a ctest preset's
#       tests source the library through INPUT_KEY_LIB too, so it is exported before the exec.
fresh; mkdir -p bin
printf 'add_test(NAME x COMMAND true)\n' > CMakeLists.txt
printf '#!/bin/sh\nprintf "%%s\\n" "${INPUT_KEY_LIB-unset}" > root\n' > bin/shipyard-ctest; chmod +x bin/shipyard-ctest
rc=0; out="$(PATH="$work/bin:$PATH" sh "$S" somepreset 2>&1)" || rc=$?
r="$(cat root)"; rm -rf bin CMakeLists.txt
[ "$rc" -eq 0 ] || fail "ctest-lib: exited $rc: $out"
case "$r" in */lib/input-key.sh) [ -r "$r" ] || fail "ctest-lib: INPUT_KEY_LIB=$r is not readable" ;; *) fail "ctest-lib: shipyard-ctest saw INPUT_KEY_LIB=$r" ;; esac

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "depth-default".
fresh; mk t.sh '' 0
rrt; [ "$(cat depth)" = full ] || fail "depth-default: locally a test must see SHIPYARD_TEST_DEPTH=full, saw: $(cat depth)"

# spec: scripts/run-repo-tests.sh header (CACHED) -- case "bats-skip-not-recorded": a bats file that skipped some cases did not pass in full.
if command -v bats >/dev/null 2>&1; then
  fresh
  printf '#!/usr/bin/env bats\n# platform: host-agnostic\n# inputs: a.txt\n@test "s" { skip "no"; }\n' > tests/s.bats
  rrt; [ "$rc" -eq 0 ] || fail "bats-skip-not-recorded: run 1 exited $rc: $out"
  rrt; has '^PASS tests/s.bats' || fail "bats-skip-not-recorded: run 2 must run the file again: $out"
fi

echo "PASS: run-repo-tests-cache"
