#!/bin/sh
# platform: host-agnostic
#   usage: run-repo-tests-lost-result-test.sh
#          A test file whose waiting subshell ends without writing its result file (as on a full disk,
#          where the rc write fails) is reported as a FAIL saying its result could not be recorded; the
#          files after it still run and print, its job slot is freed, and the runner ends non-zero
#          instead of waiting for that file forever.
#          Exit 0 clean, 1 on failure.
# spec: shipyard .superpowers/QUEUE.md "427. run-repo-tests.sh waits forever for a test whose result file could not be written"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/run-repo-tests.sh"
command -v perl > /dev/null 2>&1 || { echo "no perl: the runner runs files one at a time, with no waiter to lose -- skipping"; exit 77; }
work="$(mktemp -d "${TMPDIR:-/tmp}/run-repo-tests-lost.XXXXXX")"; trap 'rm -rf "$work"' EXIT
cd "$work"; mkdir -p tests
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
host='#!/bin/sh\n# platform: host-agnostic\n'

run_bounded() {
  _l="$1"; shift
  ( env "$@" sh "$S" > "$work/out" 2>&1; echo "$?" > "$work/rc" ) &
  _bp=$!; _n=0; hung=0
  while kill -0 "$_bp" 2> /dev/null; do
    _n=$((_n + 1))
    if [ "$_n" -gt 600 ]; then hung=1; pkill -KILL -P "$_bp" 2> /dev/null || :; kill -KILL "$_bp" 2> /dev/null || :; break; fi
    sleep 0.1 2> /dev/null || sleep 1
  done
  wait "$_bp" 2> /dev/null || :
  rc="$(cat "$work/rc" 2> /dev/null || echo none)"; rm -f "$work/rc"
  [ "$hung" -eq 0 ] || fail "$_l: the runner was still waiting after 60 s: $(cat "$work/out")"
}

printf "${host}"'w="$(ps -o ppid= -p "$PPID" | tr -d " ")"\nkill -KILL "$w"\nexit 0\n' > tests/a-lost.sh
printf "${host}exit 0\n" > tests/b.sh
for jobs in 1 2; do
  run_bounded "jobs=$jobs" MAVERICKS_TEST_JOBS="$jobs"
  [ "$hung" -eq 1 ] && continue
  [ "$rc" != 0 ] || fail "jobs=$jobs: a file whose result was lost must fail the run: $(cat "$work/out")"
  grep -q '^FAIL tests/a-lost.sh (its result could not be recorded' "$work/out" \
    || fail "jobs=$jobs: the lost file is a FAIL that says why: $(cat "$work/out")"
  grep -q '^PASS tests/b.sh' "$work/out" || fail "jobs=$jobs: the file after it still runs and prints: $(cat "$work/out")"
done

[ "$fails" -eq 0 ] || exit 1
echo "PASS: run-repo-tests-lost-result"
