#!/bin/sh
# platform: host-agnostic
#   usage: run-repo-tests.sh [ctest-preset]
#          run-repo-tests.sh --strict-host
#          run-repo-tests.sh --required-guest tests/SMOKE.sh [tests/OTHER.sh ...]
#          run-repo-tests.sh --plan PLAN --evidence NEW_DIR
#          run-repo-tests.sh --profile-results CATALOG PRIVATE_DIR
#          Plan mode captures selected observations with bound inputs and producer status.
#          Inside release acceptance, --required-guest runs explicit shell suites and fails on 77.
#          Runs this repo's tests the same way every repo does. With a preset and a CMakeLists.txt
#          declaring `add_test`, drives ctest (container-tools, tailscale); otherwise runs every
#          top-level tests/*.sh and tests/*.bats. Subdirectories are fixtures and sub-suites with
#          their own entry points, not tests to run here. Exit 77 = SKIP. A test whose header
#          declares "# platform: macOS-only -- <why>" is not run off macOS, and says so.
#          --strict-host is for a job that must prove the host-agnostic half works HERE: every test
#          must declare its host, a host-agnostic one that skips (exit 77, or a bats "# skip") FAILS,
#          and running no host-agnostic test at all fails.
#          MAVERICKS_TEST_JOBS=<n> runs up to n test files at once (default: the CPU count; 1 = one
#          after another). Results still print in file order, each file's log only if it fails.
#          A *.sh test whose own shell died on an expansion error (bash's "unbound variable",
#          "parameter null or not set" or "bad substitution", from the file or a tests/lib helper it
#          sources) FAILS whatever its exit status, and so does this runner if it dies that way.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Running a repo's
#       tests" -- a newly added test file must run the day it lands, not wait for someone to remember
#       a CI line (macports-legacy-support had 9 test files CI never ran; two had silently rotted).
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
# spec: scripts/run-repo-tests.sh header -- the line in which a shell says the test's own shell died on an
#       expansion error: it names the file as the runner ran it (or a tests/lib helper the file
#       sources), so a child that died, and whose status the test checked, is not the test's death.
# platform: on 10.9 (bash 3.2 as sh) a test under `set -eu` with an EXIT trap exits 0 from that death,
#           so its status alone cannot be believed: a crash halfway through read as a PASS.
own_death() {
  awk -v t="$1" '
    (index($0, t ":") == 1 || $0 ~ /^([^:]*\/)?tests\/lib\/[^:]+:/) &&
      $0 ~ /: (line )?[0-9]+: / &&
      $0 ~ /: (unbound variable|parameter (null or )?not set|[Bb]ad substitution)$/ { print; exit }' "$2"
}

tap_skips() { grep -Eq '^[[:space:]]*((not[[:space:]]+)?ok([[:space:]]|$).*#[[:space:]]*[sS][kK][iI][pP]|1[.][.]0([[:space:]]|$))' "$1"; }
# spec: tests/test-evidence-bats-test.sh -- an exit status without every planned TAP case is incomplete Bats execution.
inspect_bats() {
  LC_ALL=C awk '
    /^1[.][.][0-9]+[[:space:]]*$/ {
      if (plans++)bad=1
      count=substr($0,4)+0
      next
    }
    /^(ok|not ok)([[:space:]]|$)/ {
      index_value=($1=="ok" ? $2 : $3)
      if (index_value!~/^[1-9][0-9]*$/ || index_value+0!=++seen)bad=1
      if ($1=="not")failed=1
      next
    }
    /^Bail out!/ {bad=1}
    END {
      if (bad || plans!=1 || count<1 || count!=seen) print "incomplete"
      else print (failed ? "fail" : "pass")
    }
  ' "$1"
}
# spec: tests/policy-guest-required-tests-test.sh -- validate the full acceptance list before running it and reuse the bound runner verdict.
required_guest() {
  if [ "$#" -eq 0 ] || [ ! -d tests ] || [ -L tests ]; then
    echo 'usage: run-repo-tests.sh --required-guest tests/SMOKE.sh [tests/OTHER.sh ...]' >&2
    return 2
  fi
  for guest_test do
    case "$guest_test" in
      tests/*.sh) guest_name=${guest_test#tests/} ;;
      *) printf 'run-repo-tests: invalid required guest suite: %s\n' "$guest_test" >&2;return 2 ;;
    esac
    case "$guest_name" in
      -*|.*|*[!a-zA-Z0-9_.-]*)
        printf 'run-repo-tests: invalid required guest suite: %s\n' "$guest_test" >&2;return 2 ;;
    esac
    if [ ! -f "$guest_test" ] || [ ! -r "$guest_test" ] || [ -L "$guest_test" ]; then
      printf 'run-repo-tests: required guest suite is unavailable: %s\n' "$guest_test" >&2
      return 2
    fi
  done
  guest_log=$(mktemp "${TMPDIR:-/tmp}/required-guest-tests.XXXXXX") || return 2
  trap 'rm -f "$guest_log"' EXIT
  guest_status=0
  for guest_test do
    guest_rc=0
    /bin/sh "$guest_test" > "$guest_log" 2>&1 || guest_rc=$?
    guest_result=$(/bin/sh "$SELF/run-repo-tests.sh" --classify "$guest_test" "$guest_rc" "$guest_log") || return 2
    if [ "$guest_result" = pass ]; then
      printf 'PASS %s\n' "$guest_test"
    else
      printf 'FAIL %s (exit %s)\n' "$guest_test" "$guest_rc"
      cat "$guest_log"
      guest_status=1
    fi
  done
  return "$guest_status"
}
case "${1-}" in
 --required-guest) shift;required_guest "$@";exit $?;;
 --plan)shift;exec /bin/sh "$SELF/policy/run-test-plan.sh" --root "$PWD" --plan "$@";;
 --inspect-crash)
  [ $# = 3 ] && [ -n "$2" ] && [ -f "$3" ] && [ -r "$3" ] || exit 2
  shell_death=$(own_death "$2" "$3") || exit 2
  if [ -n "$shell_death" ];then printf 'crash\n';else printf 'clean\n';fi
  exit 0;;
 --inspect-bats)
  [ $# = 2 ] && [ -f "$2" ] && [ -r "$2" ] || exit 2
  inspect_bats "$2" || exit 2
  exit 0;;
 --classify)
  [ $# = 4 ] && [ -f "$4" ] || exit 2
  case "$3" in ''|*[!0-9]*)exit 2;;esac
  [ "$3" -le 255 ] || exit 2
  if [ "$3" != 0 ];then printf 'fail\n';exit 0;fi
  case "$2" in
   *.bats)
    bats_result=$(inspect_bats "$4") || exit 2
    if [ "$bats_result" != pass ];then printf 'fail\n';exit 0;fi;;
  esac
  tap_status=0;tap_skips "$4" || tap_status=$?
  case "$tap_status" in 0)printf 'fail\n';exit 0;;1);;*)exit 2;;esac
  shell_death=$(own_death "$2" "$4") || exit 2
  if [ -n "$shell_death" ];then printf 'fail\n';else printf 'pass\n';fi
  exit 0;;
esac
profile_catalog=;profile_results=;profile_pending=
if [ "${1-}" = --profile-results ];then
  # spec: tests/policy-host-profile-test.sh -- an explicit policy catalog reuses the normal process-group scheduler.
  [ "$#" -eq 3 ] && [ -f "$2" ] && [ -d "$3" ] || exit 2
  profile_catalog=$2
  profile_results=$(CDPATH='' cd "$3" && pwd -P) || exit 2
  [ ! -e "$profile_results/results.tsv" ] && [ ! -L "$profile_results/results.tsv" ] || exit 2
  shift 3
fi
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

# platform: every real macOS session -- every GitHub runner, every 10.9 box with a login shell --
#           sets TMPDIR with a trailing slash. A box running with TMPDIR unset falls back to a clean
#           /tmp and never exercises the doubled-slash path a test's own
#           `mktemp -d "$TMPDIR/x.XXXXXX"` produces everywhere else, which is how two suites shipped
#           broken and failed only in CI. Force the shape here.
: "${TMPDIR:=/tmp/}"
export TMPDIR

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

if [ ! -d tests ]; then
  if [ "$strict" -eq 1 ]; then
    echo 'run-repo-tests: no tests/ directory for the required host-agnostic suite' >&2
    exit 1
  fi
  echo "run-repo-tests: no tests/ directory — nothing to run"
  exit 0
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

rdir="$(mktemp -d "${TMPDIR:-/tmp}/run-repo-tests.XXXXXX")"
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
trap 'rrt_st=$?; rm -rf "$rdir"
      [ -z "$profile_pending" ] || rm -f "$profile_pending"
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
  IFS= read -r dhost < "$rdir/$di.host"
  IFS= read -r rc < "$rdir/$di.rc"
  log="$rdir/$di.log"
  if [ -n "$profile_catalog" ];then
    suite=${dt#tests/};suite=${suite%-test.sh}
    cp "$log" "$profile_results/logs/$suite.log" || exit 2
    printf '%s\t%s\n' "$suite" "$rc" >> "$rdir/profile.tsv" || exit 2
    printf '%s: recorded exit %s\n' "$suite" "$rc" >&2
    return 0
  fi
  # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Running a repo's tests" --
  #       under --strict-host a skip is the second kind, "broken", never the first, "needs a Mac":
  #       those are declared, and were not run at all.
  if [ "$strict" -eq 1 ] && [ "$dhost" = host-agnostic ]; then
    case "$rc" in
      77) echo "FAIL $dt (skipped, but it declares itself host-agnostic, so it must run on $os)"; sed 's/^/    | /' "$log"; status=1; return 0 ;;
      0) tap_status=0;tap_skips "$log" || tap_status=$?
         case "$tap_status" in
          0)echo "FAIL $dt (skipped some of its cases, but it declares itself host-agnostic, so they must run on $os)"; sed 's/^/    | /' "$log"; status=1; return 0;;
          1);;
          *)echo "FAIL $dt (cannot inspect skipped-case results)";status=1;return 0;;
         esac ;;
    esac
  fi
  case "$dt:$rc" in
    *.sh:0|*.sh:77)
      died="$(own_death "$dt" "$log")" || { echo "FAIL $dt (cannot inspect shell outcome)";status=1;return 0; }
      if [ -n "$died" ]; then
        echo "FAIL $dt (exit $rc, but its shell died: $died)"; sed 's/^/    | /' "$log"; status=1; return 0
      fi ;;
  esac
  case "$rc" in
    0)  echo "PASS $dt" ;;
    77) echo "SKIP $dt (unmet prerequisites)" ;;
    *)  echo "FAIL $dt (exit $rc)"; sed 's/^/    | /' "$log"; status=1 ;;
  esac
}

# spec: scripts/run-repo-tests.sh header -- results print in file order, so this prints every leading
#       file whose outcome is known and stops at the first that is not.
print_ready() {
  while [ -n "$pending" ]; do
    rest="${pending# }"; ri="${rest%% *}"
    [ -f "$rdir/$ri.msg" ] || [ -f "$rdir/$ri.rc" ] || return 0
    drain_oldest
  done
}

count_running() {
  running=0; still=""
  for r in $live; do
    [ ! -f "$rdir/$r.rc" ] || continue
    running=$((running + 1)); still="$still $r"
  done
  live="$still"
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

if [ -n "$profile_catalog" ];then
  cp "$profile_catalog" "$rdir/profile-catalog" || exit 2
  profile_catalog=$rdir/profile-catalog
  awk '
    $0 !~ /^[a-z][a-z0-9-]*$/ || seen[$0]++ {bad=1}
    END {exit bad || !NR}
  ' "$profile_catalog" || exit 2
  while IFS= read -r requested || [ -n "$requested" ];do
    [ -f "tests/$requested-test.sh" ] && [ ! -L "tests/$requested-test.sh" ] || exit 2
  done < "$profile_catalog"
  mkdir "$profile_results/logs" || exit 2
  : > "$rdir/profile.tsv"
fi
status=0
ran=0; agnostic=0; macskip=0
i=0; running=0; live=""; pending=""
for t in tests/*.sh tests/*.bats; do
  [ -f "$t" ] || continue
  if [ -n "$profile_catalog" ];then
    case "$t" in tests/*-test.sh);;*)continue;;esac
    suite=${t#tests/};suite=${suite%-test.sh}
    grep -Fxq "$suite" "$profile_catalog" || continue
  fi
  ran=$((ran + 1))
  i=$((i + 1))
  print_ready
  pending="$pending $i"
  printf '%s\n' "$t" > "$rdir/$i.name"
  host=
  if [ -z "$profile_catalog" ];then host="$(sh "$SELF/host-of.sh" "$t" 2>/dev/null)" || host="";fi
  if [ "$strict" -eq 1 ] && [ -z "$host" ]; then
    decide "FAIL $t (declares no host; --strict-host needs '# platform: host-agnostic' or '# platform: macOS-only -- <why>' in its header)" fail
    continue
  fi
  if [ "$host" = macOS-only ] && [ "$os" != Darwin ]; then
    decide "SKIP $t (macOS-only)"; macskip=$((macskip + 1)); continue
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
      perl -e '$SIG{INT} = $SIG{QUIT} = "DEFAULT"; setpgrp(0, 0) or die "run-repo-tests: cannot create test process group: $!\n"; exec @ARGV or die "run-repo-tests: exec $ARGV[0]: $!\n"' -- "$@" > "$rdir/$i.log" 2>&1 < /dev/null &
      pid=$!
      {
        printf '%s\n' "$pid" > "$rdir/$i.pid"
        rc=0; wait "$pid" || rc=$?
        printf '%s\n' "$rc" > "$rdir/$i.rc.tmp"
        mv "$rdir/$i.rc.tmp" "$rdir/$i.rc"
      } 2>/dev/null
    ) &
    printf '%s\n' "$!" > "$rdir/$i.wpid"
    live="$live $i"
  else
    rc=0
    "$@" > "$rdir/$i.log" 2>&1 < /dev/null || rc=$?
    printf '%s\n' "$rc" > "$rdir/$i.rc"
  fi
done
while [ -n "$pending" ]; do
  print_ready
  [ -z "$pending" ] || nap
done
wait
if [ -n "$profile_catalog" ];then
  awk -F '\t' '
    FILENAME==ARGV[1] {expected[$1]=1;next}
    NF!=2 || !($1 in expected) || seen[$1]++ || $2!~/^(0|[1-9][0-9]*)$/ || $2+0>255 {bad=1}
    END {for(name in expected)if(seen[name]!=1)bad=1;exit bad}
  ' "$profile_catalog" "$rdir/profile.tsv" || exit 2
  profile_pending=$(mktemp "$profile_results/results.pending.XXXXXX") || exit 2
  cp "$rdir/profile.tsv" "$profile_pending" && ln "$profile_pending" "$profile_results/results.tsv" || exit 2
  rm -f "$profile_pending";profile_pending=
fi
[ "$ran" -gt 0 ] || echo "run-repo-tests: tests/ has no *.sh or *.bats at top level"
if [ "$strict" -eq 1 ]; then
  echo "run-repo-tests: --strict-host on $os: $agnostic host-agnostic suites run, $macskip macOS-only not run"
  [ "$agnostic" -gt 0 ] || { echo "run-repo-tests: --strict-host ran no host-agnostic suite -- a gate that examined nothing has not passed"; status=1; }
fi
rrt_done=1
exit "$status"
