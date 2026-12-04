#!/bin/sh
# platform: host-agnostic
# spec: tests/test-evidence-plist-reader-test.sh -- bind the installed Stevedore invocation and bytes without executing a tool during planning.
set -eu
[ $# -ge 1 ] && [ -d "$1" ] || exit 2
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
newline='
'
evidence_root=$(CDPATH='' cd "$1" && pwd -P && printf '.') || exit 2
evidence_root=${evidence_root%"$newline".}
shift
# spec: scripts/policy/test-evidence-library.sh -- exclude the physical prepared, distribution and evidence directories from tool resolution.
for boundary in "$@";do
 shift
 [ -n "$boundary" ] || continue
 if [ -d "$boundary" ];then
  boundary=$(CDPATH='' cd "$boundary" && pwd -P && printf '.') || exit 2
  boundary=${boundary%"$newline".}
 fi
 set -- "$@" "$boundary"
done
. "$SELF/test-evidence-library.sh"
evidence_prepare_path "$@" || exit 2
invocation=$(command -v stevedore) || exit 2
case "$invocation" in /*);;*)exit 2;;esac
cursor=$invocation;links=0
while :;do
 parent=$(CDPATH='' cd "${cursor%/*}" && pwd -P && printf '.') || exit 2
 parent=${parent%"$newline".}
 cursor=$parent/${cursor##*/}
 for boundary in "$evidence_root" "$@";do
  case "$cursor" in "${boundary%/}"/*)exit 2;;esac
 done
 [ -L "$cursor" ] || break
 links=$((links+1));[ "$links" -le 40 ] || exit 2
 # platform: Bash 3.2 command substitution strips trailing newlines, so a suffix preserves the literal link target.
 target=$(readlink -n "$cursor" && printf '.') || exit 2
 target=${target%.}
 case "$target" in /*)cursor=$target;;*)cursor=$parent/$target;;esac
done
[ -f "$cursor" ] && [ -x "$cursor" ] || exit 2
evidence_work=$(mktemp -d "${TMPDIR:-/tmp}/plist-reader-binding.XXXXXX") || exit 2
trap 'rm -rf "$evidence_work"' EXIT
bytes=$(evidence_hash "$cursor") || exit 2
invoked=$(printf '%s' "$invocation" | sh "$SELF/format.sh" encode) || exit 2
resolved=$(printf '%s' "$cursor" | sh "$SELF/format.sh" encode) || exit 2
printf 'shipyard-plist-reader/v1\n%s\n%s\n%s\n' "$invoked" "$resolved" "$bytes" > "$evidence_work/identity"
binding=$(evidence_hash "$evidence_work/identity") || exit 2
printf '%s\t%s\n' "$binding" "$invoked"
