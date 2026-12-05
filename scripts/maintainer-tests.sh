#!/bin/sh
# platform: host-agnostic
#   usage: maintainer-tests.sh [--list | --require-passed] BOX
#          Runs every tests/maintainer-tests line for BOX (10.9 or golden-gate), one after another,
#          with SHIPYARD_ON_TARGET=1, and prints PASS, FAIL or SKIP (exit 77) for each, with a failed
#          test's output. --list prints the selected test paths without running them.
#          --require-passed also exits 1 for skipped tests. Exit 2 on invalid inputs.
set -eu
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
mode=run
case "${1-}" in --list)mode=list;shift;;--require-passed)mode=strict;shift;;esac
[ $# -eq 1 ] && [ -n "$1" ] || { echo "usage: maintainer-tests.sh [--list | --require-passed] BOX" >&2; exit 2; }
box=$1
cd "$root"
list=$(LC_ALL=C awk -v box="$box" '
  /^[[:space:]]*#/ || NF==0 {next}
  NF!=2 || $1!~/^[A-Za-z0-9_.-]+$/ ||
   $2!~/^tests\/[A-Za-z0-9_-][A-Za-z0-9_.-]*(\/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*[.](sh|bats)$/ || seen[$1,$2]++ {bad=1;next}
  $1==box {print $2}
  END {exit bad?2:0}
' tests/maintainer-tests) || { echo 'maintainer-tests: malformed or duplicate test list entries' >&2;exit 2; }
[ -n "$list" ] || { echo "maintainer-tests: tests/maintainer-tests has no lines for '$box'" >&2; exit 2; }
for t in $list;do
  parent=$(CDPATH='' cd "$(dirname "$t")" && pwd -P) || exit 2
  if [ ! -f "$t" ] || [ -L "$t" ];then
    printf 'maintainer-tests: unavailable regular test %s\n' "$t" >&2;exit 2
  fi
  case "$parent/" in "$root/tests/"*);;*)exit 2;;esac
done
if [ "$mode" = list ];then printf '%s\n' "$list";exit 0;fi
SHIPYARD_ON_TARGET=1; export SHIPYARD_ON_TARGET
log="$(mktemp "${TMPDIR:-/tmp}/maintainer-tests.XXXXXX")"; trap 'rm -f "$log"' EXIT
pass=0; fail=0; skip=0
for t in $list; do
  case "$t" in *.bats) set -- bats "$t" ;; *) set -- sh "$t" ;; esac
  rc=0; "$@" > "$log" 2>&1 < /dev/null || rc=$?
  if [ "$mode" = strict ] && [ "$rc" -eq 0 ];then
    if verdict=$(sh "$root/scripts/run-repo-tests.sh" --classify "$t" "$rc" "$log");then
      [ "$verdict" = pass ] || rc=1
    else
      printf 'maintainer-tests: cannot classify %s\n' "$t" >> "$log"
      rc=1
    fi
  fi
  case "$rc" in
    0) echo "PASS $t"; pass=$((pass + 1)) ;;
    77) echo "SKIP $t ($(tail -1 "$log"))"; skip=$((skip + 1)) ;;
    *) echo "FAIL $t (exit $rc)"; sed 's/^/    | /' "$log"; fail=$((fail + 1)) ;;
  esac
done
echo "maintainer-tests $box: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
[ "$mode" != strict ] || [ "$skip" -eq 0 ]
