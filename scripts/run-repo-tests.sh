#!/bin/sh
# platform: host-agnostic
#   usage: run-repo-tests.sh [ctest-preset]
#          run-repo-tests.sh --strict-host
#          Runs this repo's tests the same way every repo does. With a preset and a CMakeLists.txt
#          declaring `add_test`, drives ctest (container-tools, tailscale); otherwise runs every
#          top-level tests/*.sh and tests/*.bats. Subdirectories are fixtures and sub-suites with
#          their own entry points, not tests to run here. Exit 77 = SKIP. A test whose header
#          declares "# platform: macOS-only -- <why>" is not run off macOS, and says so. On a Mac, a
#          macOS-only test that tests/maintainer-tests lists ("<box> <test>") runs only on a box it names:
#          10.9 (macOS 10.9.x) or golden-gate (an arm64 Mac); elsewhere it is a SKIP naming the box it
#          needs and the box this Mac is. Host-agnostic tests run everywhere, listed or not.
#          --strict-host is for a job that must prove the host-agnostic half works HERE: every test
#          must declare its host, a host-agnostic one that skips (exit 77, or a bats "# skip") FAILS,
#          and running no host-agnostic test at all fails.
#          MAVERICKS_TEST_JOBS=<n> runs up to n test files at once (default: the CPU count in CI, where
#          CI is set; 2 on a developer's machine, which many sessions share; 1 = one after another). Results still print in file order, each file's log only if it fails.
#          Each file that ran ends its PASS/FAIL/SKIP line with its wall time in whole seconds,
#          " [<n>s]", and the run ends with a "ten slowest" block, "  <n>s <file>" slowest first.
#          Seconds come from `date +%s`; a host whose date lacks it prints no seconds and no block.
#          However the runner stops -- INT, TERM, HUP, or killed outright -- every file still running
#          is stopped with all it started: TERM, then KILL 3 seconds on.
#          A file whose result cannot be recorded (the rc write fails, as on a full disk) FAILS, saying so,
#          and frees its slot; the runner never waits for a result that cannot come.
#          A *.sh test whose own shell died on an expansion error (bash's "unbound variable",
#          "parameter null or not set" or "bad substitution", from the file or a tests/lib helper it
#          sources) FAILS whatever its exit status, and so does this runner if it dies that way.
#          A test whose header has a "# inputs: <glob>..." line (scripts/lib/input-key.sh) and whose
#          key already holds a full pass is not run: it prints "CACHED <file> (key <first 12 hex>)",
#          neither PASS nor SKIP, and the run ends with "run-repo-tests: <n> CACHED (inputs unchanged
#          since a full pass; SHIPYARD_NO_CACHE=1 runs them)". A test with such a line that exits 0
#          (a bats file with no skipped case) records its pass under its key, unless
#          SHIPYARD_TEST_DEPTH is subset. CI (set and non-empty) and SHIPYARD_NO_CACHE (non-empty)
#          neither read nor record passes.
#          Every test sees SHIPYARD_TEST_DEPTH: the caller's when set, else subset in CI and full
#          elsewhere. In CI, SHIPYARD_CACHE_ROOT, unless the caller set it, is a directory inside
#          this run's results directory, so fixtures are shared within the run and go with it.
#          A test with an "# inputs:" line whose key cannot be made runs, and its result line ends
#          " (no input key: <the library's first line of reason>)". Every test, a ctest preset's
#          included, sees INPUT_KEY_LIB, the library's absolute path, to source.
#          No test sees a git variable that points git elsewhere (GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE
#          and the like, as a hook or `git rebase --exec` exports them): they override `git -C`, so a
#          test's own `git -C "$tmp" commit` would commit into the caller's checkout.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Running a repo's
#       tests" -- a newly added test file must run the day it lands, not wait for someone to remember
#       a CI line (macports-legacy-support had 9 test files CI never ran; two had silently rotted).
set -eu
# spec: tests/run-repo-tests-git-env-test.sh -- a leaked GIT_DIR made a test commit into the caller's checkout (QUEUE 363)
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR GIT_NAMESPACE GIT_PREFIX
SELF="$(cd "$(dirname "$0")" && pwd)"
preset=""; strict=0
for a in "$@"; do
  case "$a" in
    --strict-host) strict=1 ;;
    -*) echo "usage: run-repo-tests.sh [ctest-preset] | --strict-host" >&2; exit 2 ;;
    *) preset="$a" ;;
  esac
done
if [ "$strict" -eq 1 ] && [ -n "$preset" ]; then
  echo "run-repo-tests: --strict-host reads each test file's declared host, and a ctest preset runs ctest's own list instead -- pass one or the other" >&2
  exit 2
fi
os="$(uname -s)"
box=
if [ "$os" = Darwin ]; then
  # platform: guarded macOS-only call -- only when uname says Darwin
  case "$(sw_vers -productVersion 2>/dev/null)" in
    10.9|10.9.*) box=10.9 ;;
    *) if [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then box=golden-gate; fi ;;
  esac
fi

# platform: every real macOS session -- every GitHub runner, every 10.9 box with a login shell --
#           sets TMPDIR with a trailing slash. A box running with TMPDIR unset falls back to a clean
#           /tmp and never exercises the doubled-slash path a test's own
#           `mktemp -d "$TMPDIR/x.XXXXXX"` produces everywhere else, which is how two suites shipped
#           broken and failed only in CI. Force the shape here.
: "${TMPDIR:=/tmp/}"
export TMPDIR

# spec: scripts/run-repo-tests.sh header -- the depth every test sees; a caller's own value stands.
if [ -z "${SHIPYARD_TEST_DEPTH+set}" ]; then
  if [ -n "${CI-}" ]; then SHIPYARD_TEST_DEPTH=subset; else SHIPYARD_TEST_DEPTH=full; fi
  export SHIPYARD_TEST_DEPTH
fi

# spec: scripts/lib/input-key.sh header -- under dash a sourced file cannot learn its own path, so
#       the runner names it, before the ctest exec too: every test, a ctest preset's included,
#       sources "$INPUT_KEY_LIB", and the same absolute path keys its fixture_path calls alike.
INPUT_KEY_LIB="$SELF/lib/input-key.sh"; export INPUT_KEY_LIB

if [ -n "$preset" ] && [ -f CMakeLists.txt ] && grep -q 'add_test' CMakeLists.txt; then
  # platform: shipyard-ctest, not ctest -- the tree under test was configured by shipyard-cmake, so
  #           its CTestTestfiles name that cmake's own generator. Guarded because install@v1 installs
  #           the pkg only on a macOS runner: on Linux there is no pkg, shipyard-ctest is simply
  #           absent, and a bare `exec` would end the run with "not found" and no hint that the
  #           missing thing is an install step rather than a broken test.
  command -v shipyard-ctest >/dev/null 2>&1 || {
    echo "run-repo-tests: shipyard-ctest not found, and a ctest preset ($preset) was asked for" >&2
    echo "    the shipyard pkg provides shipyard-cmake/ctest/cpack in /usr/local/mavergreen/bin;" >&2
    echo "    install@v1 installs it on a macOS runner, and there is no pkg for Linux --" >&2
    echo "    a Linux job cannot run a shipyard-configured ctest preset" >&2
    exit 1
  }
  echo "run-repo-tests: shipyard-ctest --preset $preset"
  exec shipyard-ctest --preset "$preset" --output-on-failure
fi

[ -d tests ] || { echo "run-repo-tests: no tests/ directory — nothing to run"; exit 0; }

. "$INPUT_KEY_LIB"

if [ "${MAVERICKS_TEST_JOBS+set}" = set ]; then
  jobs="$MAVERICKS_TEST_JOBS"
  case "$jobs" in
    ''|*[!0-9]*) jobs="" ;;
    *) [ "$jobs" -gt 0 ] 2>/dev/null || jobs="" ;;
  esac
  [ -n "$jobs" ] || {
    echo "run-repo-tests: MAVERICKS_TEST_JOBS must be a positive integer, got '$MAVERICKS_TEST_JOBS'" >&2
    exit 2
  }
elif [ -z "${CI-}" ]; then
  jobs=2
else
  # platform: no one command reports the CPU count everywhere -- getconf on Linux and modern macOS,
  #           sysctl on a 10.9 box without it, nproc on a minimal Linux image.
  jobs=""
  for probe in "getconf _NPROCESSORS_ONLN" "sysctl -n hw.ncpu" nproc; do
    jobs="$($probe 2>/dev/null)" || jobs=""
    case "$jobs" in ''|*[!0-9]*|0) jobs="" ;; *) break ;; esac
  done
  : "${jobs:=1}"
fi

# platform: the launcher is perl because no POSIX sh can do what a parallel run needs. A background
#           job in a non-interactive shell starts with SIGINT and SIGQUIT ignored, and a signal
#           ignored at entry cannot be trapped, so a test that traps INT (fetch_pinned_source.bats,
#           mavergreen-helper-test.sh) would silently lose its trap. `set -m` is no way out: dash
#           without a tty (every Linux CI step) prints "can't access tty" and leaves job control
#           off. perl resets both signals and gives the file its own process group. Without perl
#           the files run one at a time in the foreground, exactly as before parallelism existed.
have_perl=0
command -v perl >/dev/null 2>&1 && have_perl=1
[ "$have_perl" -eq 1 ] || jobs=1
# platform: a runner killed outright (KILL, or a CI cancel that reaches only it) traps nothing, so
#           the launcher supervises: it leads the file's process group, runs the file as its child,
#           relays its exit status (128 + the signal, as a shell reports one), and, once the runner
#           is gone (killed, or stopped by a signal it trapped), sends the group TERM and, 3 seconds on, KILL, so a
#           file that ignores TERM does not outlive the run either (QUEUE 250). It ignores the
#           signals the runner sends the group, so it outlives the file to report it.
runner=$$
supervise='
use POSIX ":sys_wait_h";
my ($runner, $grace, @cmd) = @ARGV;
$SIG{INT} = $SIG{QUIT} = "DEFAULT";
setpgrp(0, 0);
my $pid = fork;
defined $pid or die "run-repo-tests: fork: $!\n";
if (!$pid) { exec @cmd or die "run-repo-tests: exec $cmd[0]: $!\n"; }
$SIG{$_} = "IGNORE" for qw(INT QUIT TERM HUP);
my $gone;
while (1) {
  if (waitpid($pid, WNOHANG) == $pid) { exit($? & 127 ? 128 + ($? & 127) : $? >> 8); }
  if (!defined $gone && !kill(0, $runner)) { $gone = time; kill "TERM", -$$; }
  if (defined $gone && time - $gone >= $grace) { kill "KILL", -$$; }
  select(undef, undef, undef, 0.2);
}'

rdir="$(mktemp -d "${TMPDIR:-/tmp}/run-repo-tests.XXXXXX")"
# spec: scripts/run-repo-tests.sh header -- CI never reuses a fixture across runs: its cache root is
#       this run's, removed with $rdir. An empty value is the library's default root, so it counts
#       as unset here.
if [ -n "${CI-}" ] && [ -z "${SHIPYARD_CACHE_ROOT-}" ]; then
  SHIPYARD_CACHE_ROOT="$rdir/cache"; export SHIPYARD_CACHE_ROOT
fi
# platform: each file's pid is its perl launcher's, which made itself a process-group leader, so a
#           signal to "-pid" reaches the file and everything it started, not just the shell running
#           it. Closing a terminal sends HUP, which would otherwise orphan every running file. Each
#           running file's waiting subshell is stopped too, and a bare `wait` reaps them all: left
#           alive, one could write into the results directory while the EXIT trap removes it, and
#           the removal would fail. Only a file with no rc file yet gets a signal: a finished
#           wrapper's pid is freed once the shell reaps it and may belong to an unrelated process.
stop_running() {
  for f in "$rdir"/*.pid; do
    [ -f "$f" ] || continue
    [ ! -f "${f%.pid}.rc" ] || continue
    IFS= read -r p < "$f"
    kill -s TERM -- "-$p" 2>/dev/null || kill -s TERM "$p" 2>/dev/null || :
    if [ -f "${f%.pid}.wpid" ]; then
      IFS= read -r w < "${f%.pid}.wpid"
      kill -s TERM "$w" 2>/dev/null || :
    fi
  done
  wait 2>/dev/null || :
}
# platform: 10.9's sh is bash 3.2, which exits 0 when `set -eu` kills a script on an unset variable
#           and an EXIT trap then succeeds: the trap runs with $? 0 and that status stands. This runner
#           dying so would report every file it never ran as nothing at all, and pass. It finishes
#           only through the `rrt_done=1; exit` at its end (or an INT/TERM/HUP exit, which is non-zero).
# spec: scripts/lib/input-key.sh fixture_path -- a published fixture is read-only, and a CI run's
#       cache root is inside $rdir, so it is made writable before the removal.
trap 'rrt_st=$?; [ ! -d "$rdir/cache" ] || chmod -R u+w "$rdir/cache" 2>/dev/null || :; rm -rf "$rdir"
      if [ "$rrt_st" = 0 ] && [ "${rrt_done:-}" != 1 ]; then
        echo "run-repo-tests: stopped before it finished (the shell error above) -- failing the run" >&2; exit 70
      fi' EXIT
trap 'stop_running; exit 130' INT TERM
trap 'stop_running; exit 129' HUP

# platform: POSIX sh has no `wait -n` (bash 3.2 on 10.9 lacks it), so a file's completion is the
#           appearance of its rc file, written by the subshell that waits on its launcher. Any
#           finished file frees its slot at once; results still print in file order, each when
#           every file before it has printed.
drain_oldest() {
  rest="${pending# }"; di="${rest%% *}"; pending="${rest#"$di"}"
  IFS= read -r dt < "$rdir/$di.name"
  if [ -f "$rdir/$di.msg" ]; then
    IFS= read -r dmsg < "$rdir/$di.msg"; echo "$dmsg"
    [ ! -f "$rdir/$di.failed" ] || status=1
    return 0
  fi
  if [ ! -f "$rdir/$di.rc" ]; then
    echo "FAIL $dt (its result could not be recorded: the shell waiting for it ended without writing $di.rc, as a full disk makes it)"
    sed 's/^/    | /' "$rdir/$di.log" 2>/dev/null || :; status=1; return 0
  fi
  IFS= read -r dhost < "$rdir/$di.host"
  IFS= read -r rc < "$rdir/$di.rc" || rc=""
  [ -n "$rc" ] || { echo "FAIL $dt (its result could not be recorded: $di.rc is empty, as a full disk leaves it)"; sed 's/^/    | /' "$rdir/$di.log" 2>/dev/null || :; status=1; return 0; }
  # spec: scripts/run-repo-tests.sh header (seconds) -- tm is the file's wall time in seconds (dt is its
  #       NAME), "" when no clock reading was possible; tms is the suffix appended to its line.
  tm=""; tms=""
  [ ! -f "$rdir/$di.secs" ] || IFS= read -r tm < "$rdir/$di.secs" || tm=""
  [ -z "$tm" ] || { tms=" [${tm}s]"; printf '%s %s\n' "$tm" "$dt" >> "$rdir/times"; }
  # spec: scripts/run-repo-tests.sh header (no input key) -- a declared test that got no key says
  #       why after its time, on whatever line it prints.
  if [ -f "$rdir/$di.nokey" ]; then IFS= read -r nks < "$rdir/$di.nokey" || :; tms="$tms (no input key: $nks)"; fi
  log="$rdir/$di.log"
  # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Running a repo's tests" --
  #       under --strict-host a skip is the second kind, "broken", never the first, "needs a Mac":
  #       those are declared, and were not run at all.
  if [ "$strict" -eq 1 ] && [ "$dhost" = host-agnostic ]; then
    case "$rc" in
      77) echo "FAIL $dt (skipped, but it declares itself host-agnostic, so it must run on $os)$tms"; sed 's/^/    | /' "$log"; status=1; return 0 ;;
      0) if grep -q '^ok [0-9][0-9]* .*# skip' "$log"; then
           echo "FAIL $dt (skipped some of its cases, but it declares itself host-agnostic, so they must run on $os)$tms"; sed 's/^/    | /' "$log"; status=1; return 0
         fi ;;
    esac
  fi
  case "$dt:$rc" in
    *.sh:0|*.sh:77)
      died="$(own_death "$dt" "$log")"
      if [ -n "$died" ]; then
        echo "FAIL $dt (exit $rc, but its shell died: $died)$tms"; sed 's/^/    | /' "$log"; status=1; return 0
      fi ;;
  esac
  # spec: scripts/run-repo-tests.sh header (CACHED) -- only a full pass is recorded: exit 0, a shell
  #       that did not die (checked above), and no bats case skipped. record_pass itself refuses a
  #       subset, CI or SHIPYARD_NO_CACHE run.
  if [ "$rc" = 0 ] && [ -f "$rdir/$di.key" ] && ! grep -q '^ok [0-9][0-9]* .*# skip' "$log"; then
    IFS= read -r dkey < "$rdir/$di.key"
    record_pass "$dt" "$dkey" || :
  fi
  case "$rc" in
    0)  echo "PASS $dt$tms" ;;
    77) echo "SKIP $dt (unmet prerequisites)$tms" ;;
    *)  echo "FAIL $dt (exit $rc)$tms"; sed 's/^/    | /' "$log"; status=1 ;;
  esac
}

# spec: scripts/run-repo-tests.sh header -- the line in which bash says the test's own shell died on an
#       expansion error: it names the file as the runner ran it (or a tests/lib helper the file
#       sources), so a child that died, and whose status the test checked, is not the test's death.
# platform: on 10.9 (bash 3.2 as sh) a test under `set -eu` with an EXIT trap exits 0 from that death,
#           so its status alone cannot be believed: a crash halfway through read as a PASS.
own_death() {
  awk -v t="$1" '
    (index($0, t ": line ") == 1 || $0 ~ /^([^:]*\/)?tests\/lib\/[^:\/]*: line /) &&
      $0 ~ /: line [0-9]+: .*: (unbound variable|parameter null or not set|bad substitution)$/ { print; exit }' "$2"
}

# spec: scripts/run-repo-tests.sh header -- results print in file order, so this prints every leading
#       file whose outcome is known and stops at the first that is not.
print_ready() {
  while [ -n "$pending" ]; do
    rest="${pending# }"; ri="${rest%% *}"
    [ -f "$rdir/$ri.msg" ] || [ -f "$rdir/$ri.rc" ] || lost "$ri" || return 0
    drain_oldest
  done
}

# spec: tests/run-repo-tests-lost-result-test.sh -- a file whose waiting subshell is gone with no rc
#       file will never get one (its write failed, QUEUE 427): it frees its slot and prints as a FAIL.
# platform: kill -0 succeeds on a zombie, and a shell may leave a finished background job unreaped
#           until its next wait, so a waiter ps calls Z is gone too. ps runs only once the file's
#           launcher is gone, so a running file costs no process per check. Without a ps that
#           answers, a waiter counts as alive, which is waiting as before.
lost() {
  eval "_lw=\${rrt_waiter_$1:-}"
  [ -n "$_lw" ] && [ ! -f "$rdir/$1.rc" ] || return 1
  _ll=""; [ ! -f "$rdir/$1.pid" ] || IFS= read -r _ll < "$rdir/$1.pid" || _ll=""
  if [ -n "$_ll" ] && kill -0 "$_ll" 2>/dev/null; then return 1; fi
  if kill -0 "$_lw" 2>/dev/null; then
    case "$(ps -o stat= -p "$_lw" 2>/dev/null || :)" in Z*|' Z'*) ;; *) return 1 ;; esac
  fi
  [ ! -f "$rdir/$1.rc" ]
}

count_running() {
  running=0; still=""
  for r in $live; do
    [ ! -f "$rdir/$r.rc" ] || continue
    ! lost "$r" || continue
    running=$((running + 1)); still="$still $r"
  done
  live="$still"
}

# platform: POSIX sh has no sub-second clock and no `times` for a child, so a file's wall time is the
#           difference of two `date +%s` readings -- whole seconds, which is all a 28-minute suite
#           needs. `date +%s` is not in POSIX, but BSD (10.9 included), GNU and busybox all have it;
#           a date that echoes "%s" back or prints anything non-numeric yields no reading, and the
#           file then simply carries no seconds.
now() {
  nw="$(date +%s 2>/dev/null)" || nw=""
  case "$nw" in ''|*[!0-9]*) nw="" ;; esac
  printf '%s\n' "$nw"
}
# platform: elapsed START END prints END - START, or nothing when either reading is missing -- a
#           date without %s gave none, and a file with no reading carries no seconds.
elapsed() {
  case "${1:-}:${2:-}" in
    ''|:*|*:) return 0 ;;
  esac
  el=$(($2 - $1)); [ "$el" -ge 0 ] || el=0
  printf '%s\n' "$el"
}

# platform: nothing in POSIX sh sleeps until a file appears, so the runner polls. 0.2 s is a
#           fraction of the shortest test; a sleep that rejects fractions (older BSD) takes 1 s.
nap() { sleep 0.2 2>/dev/null || sleep 1; }

# spec: scripts/run-repo-tests.sh header -- a file whose outcome is known before it would run (no
#       host declared, macOS-only off macOS, no bats) prints in its own place in file order, so its
#       message waits in the results directory until its turn.
decide() {
  printf '%s\n' "$1" > "$rdir/$i.msg"
  [ "${2:-}" != fail ] || : > "$rdir/$i.failed"
}

status=0
ran=0; agnostic=0; macskip=0; cached=0
i=0; running=0; live=""; pending=""
for t in tests/*.sh tests/*.bats; do
  [ -f "$t" ] || continue
  ran=$((ran + 1))
  i=$((i + 1))
  print_ready
  pending="$pending $i"
  printf '%s\n' "$t" > "$rdir/$i.name"
  host="$(sh "$SELF/host-of.sh" "$t" 2>/dev/null)" || host=""
  if [ "$strict" -eq 1 ] && [ -z "$host" ]; then
    decide "FAIL $t (declares no host; --strict-host needs '# platform: host-agnostic' or '# platform: macOS-only -- <why>' in its header)" fail
    continue
  fi
  if [ "$host" = macOS-only ] && [ "$os" != Darwin ]; then
    decide "SKIP $t (macOS-only)"; macskip=$((macskip + 1)); continue
  fi
  if [ "$host" = macOS-only ] && [ -f tests/maintainer-tests ]; then
    boxes="$(awk -v t="$t" '$2 == t { printf "%s%s", sep, $1; sep = " or " }' tests/maintainer-tests)"
    case " $boxes " in
      "  "|*" $box "*) ;;
      *) decide "SKIP $t (tests/maintainer-tests runs it on $boxes; this Mac is ${box:-neither 10.9 nor golden-gate})"
         macskip=$((macskip + 1)); continue ;;
    esac
  fi
  [ "$host" != host-agnostic ] || agnostic=$((agnostic + 1))
  printf '%s\n' "$host" > "$rdir/$i.host"
  case "$t" in
    *.bats)
      command -v bats >/dev/null 2>&1 || {
        decide "FAIL $t (bats not installed -- install@v1 provides it in CI; 'brew install bats-core' locally)" fail
        continue
      }
      set -- bats "$t" ;;
    *) set -- sh "$t" ;;
  esac
  # spec: scripts/run-repo-tests.sh header (CACHED) -- decided here, before launch, so a CACHED test
  #       starts no process. Only a header with an "# inputs:" line (the library's own parser,
  #       ik_tokens) is eligible; ik_pass_off is the library's own CI / SHIPYARD_NO_CACHE rule. A key
  #       that cannot be made just runs the test, which then records nothing, and the first line of
  #       the library's reason, less its "input-key: ", goes in .nokey for the result line.
  if ! ik_pass_off && [ -n "$(ik_tokens "$t")" ]; then
    if key="$(input_key "$t" 2> "$rdir/$i.kerr")"; then
      if pass_recorded "$t" "$key"; then
        decide "CACHED $t (key $(printf '%.12s' "$key"))"; cached=$((cached + 1)); continue
      fi
      printf '%s\n' "$key" > "$rdir/$i.key"
    else
      nk="$(head -n 1 "$rdir/$i.kerr")"; nk=${nk#input-key: }
      printf '%s\n' "${nk:-no reason given}" > "$rdir/$i.nokey"
    fi
  fi
  if [ "$have_perl" -eq 1 ]; then
    while :; do
      print_ready; count_running
      if [ "$running" -lt "$jobs" ]; then break; fi
      nap
    done
    # platform: the subshell records the launcher's pid, waits for it, and publishes its exit status
    #           by rename so the rc file appears whole. Its errors are muted: an orphan left by a
    #           killed runner finds the results directory gone.
    (
      t0="$(now)"
      perl -e "$supervise" -- "$runner" 3 "$@" > "$rdir/$i.log" 2>&1 < /dev/null &
      pid=$!
      {
        printf '%s\n' "$pid" > "$rdir/$i.pid"
        rc=0; wait "$pid" || rc=$?
        elapsed "$t0" "$(now)" > "$rdir/$i.secs"
        printf '%s\n' "$rc" > "$rdir/$i.rc.tmp"
        mv "$rdir/$i.rc.tmp" "$rdir/$i.rc"
      } 2>/dev/null
    ) &
    eval "rrt_waiter_$i=\$!"
    printf '%s\n' "$!" > "$rdir/$i.wpid"
    live="$live $i"
  else
    rc=0; t0="$(now)"
    "$@" > "$rdir/$i.log" 2>&1 || rc=$?
    elapsed "$t0" "$(now)" > "$rdir/$i.secs"
    printf '%s\n' "$rc" > "$rdir/$i.rc"
  fi
done
while [ -n "$pending" ]; do
  print_ready
  [ -z "$pending" ] || nap
done
wait
[ "$ran" -gt 0 ] || echo "run-repo-tests: tests/ has no *.sh or *.bats at top level"
# spec: scripts/run-repo-tests.sh header (seconds) -- the ten slowest files, slowest first, ties in name
#       order. Printed only when some file was timed. Placed before the --strict-host summary line.
if [ -s "$rdir/times" ]; then
  echo "run-repo-tests: ten slowest"
  sort -k1,1nr -k2 "$rdir/times" | head -n 10 | while IFS=' ' read -r ts tn; do
    printf '  %ss %s\n' "$ts" "$tn"
  done
fi
[ "$cached" -eq 0 ] || echo "run-repo-tests: $cached CACHED (inputs unchanged since a full pass; SHIPYARD_NO_CACHE=1 runs them)"
if [ "$strict" -eq 1 ]; then
  echo "run-repo-tests: --strict-host on $os: $agnostic host-agnostic suites run, $macskip macOS-only not run"
  [ "$agnostic" -gt 0 ] || { echo "run-repo-tests: --strict-host ran no host-agnostic suite -- a gate that examined nothing has not passed"; status=1; }
fi
rrt_done=1
exit "$status"
