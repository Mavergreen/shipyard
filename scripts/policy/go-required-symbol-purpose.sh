#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-required-symbol-purpose-test.sh -- verify the native go127 package's two selected executables against its packaged archive.
set -eu
[ "$#" -eq 4 ] || exit 2
objdump=$1;nm=$2;ar=$3;volume=$4
for reader in "$objdump" "$nm" "$ar";do
  [ -n "$reader" ] && [ -x "$reader" ] || { echo 'required-symbol-purpose: pinned Mach-O readers are unavailable' >&2;exit 2; }
done
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$here/../lib/standalone-tree.sh"
scope=usr/local/mavergreen/go127
archive_path=$scope/lib/librecaulk.a
archive=$volume/$archive_path
w=$(mktemp -d "${TMPDIR:-/tmp}/go-required-symbol.XXXXXX")
trap 'rm -rf "$w"' EXIT
if ! shipyard_standalone_real_parents "$volume" "$archive_path" || [ ! -f "$archive" ] || [ -L "$archive" ];then
  echo 'lib/librecaulk.a missing'
  exit 1
fi
"$nm" -A --defined-only "$archive" > "$w/symbols" || exit 2
member=$(LC_ALL=C TARGET_ARCHIVE="$archive" awk '
  $NF=="_clock_gettime" && $(NF-1)=="T" {
    prefix=ENVIRON["TARGET_ARCHIVE"] ":"
    if(index($0,prefix)!=1)bad=1
    record=substr($0,length(prefix)+1)
    if(record!~/^[A-Za-z0-9_.+-]+:/)bad=1
    sub(/:.*/,"",record)
    member=record;n++
  }
  END {if(bad)exit 2;if(n!=1)exit 1;print member}
' "$w/symbols") || {
  status=$?
  [ "$status" -eq 1 ] || exit 2
  echo 'lib/librecaulk.a must define exactly one _clock_gettime provider'
  exit 1
}
status=0
for name in go gofmt;do
  path=$scope/bin/$name
  if ! shipyard_standalone_real_parents "$volume" "$path" || [ ! -f "$volume/$path" ] || [ -L "$volume/$path" ];then
    printf 'bin/%s missing\n' "$name"
    status=1
    continue
  fi
  result=0
  sh "$here/required-symbol-purpose.sh" --readers "$objdump" "$ar" "$volume/$path" \
    _runtime.walltime_trampoline.abi0 _clock_gettime "$archive" "$member" > "$w/out" 2> "$w/error" || result=$?
  case "$result" in
    0) printf 'bin/%s pass\n' "$name";;
    1) printf 'bin/%s %s\n' "$name" "$(cat "$w/error")";status=1;;
    *) cat "$w/error" >&2;exit 2;;
  esac
done
exit "$status"
