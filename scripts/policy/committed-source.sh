#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-committed-source-test.sh -- original commit contents, link bytes and executable kinds match an unchanged complete source snapshot, independent of index stat hints.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;snapshot=;revision=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--revision)revision=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ ! -L "$snapshot" ] || exit 2
case "${#revision}" in 40|64);;*)exit 2;;esac
case "$revision" in *[!0-9a-f]*)exit 2;;esac
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/committed-source.XXXXXX");finished=0
trap 'rc=$?;rm -rf "$w";if [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$snapshot" "$w/provided";tr -d '\000' < "$w/provided" > "$w/nonul";cmp -s "$w/provided" "$w/nonul" || exit 2
sh "$SELF/format.sh" validate "$w/provided" || exit 2
sh "$SELF/snapshot.sh" --root "$root" --out "$w/before" || exit 2
cmp -s "$w/provided" "$w/before" || exit 2
sh "$SELF/git-read.sh" "$root" ls-tree -r --full-tree "$revision" > "$w/tree" 2> "$w/error" || exit 2
[ ! -s "$w/error" ] || { cat "$w/error" >&2;exit 2; }
status=0
awk -f "$SELF/committed-source.awk" "$w/tree" "$w/provided" > "$w/subjects" || status=$?
case "$status" in 0|1);;*)exit 2;;esac
tab=$(printf '\t')
while IFS="$tab" read -r encoded kind;do
 path=$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode) || exit 2
 parent=$path
 while :;do
  case "$parent" in */*)parent=${parent%/*};;*)break;;esac
  if [ ! -d "$root/$parent" ] || [ -L "$root/$parent" ];then status=1;break;fi
 done
 [ "$status" = 0 ] || break
 sh "$SELF/git-read.sh" "$root" show "$revision:$path" > "$w/committed" 2> "$w/error" || { cat "$w/error" >&2;exit 2; }
 [ ! -s "$w/error" ] || { cat "$w/error" >&2;exit 2; }
 case "$kind" in
  file)
   [ -f "$root/$path" ] && [ ! -L "$root/$path" ] || { status=1;break; }
   current=$root/$path;;
  symlink)
   [ -L "$root/$path" ] || { status=1;break; }
   readlink -n "$root/$path" > "$w/current" || exit 2
   current=$w/current;;
  *)exit 2;;
 esac
 cmp_status=0;cmp -s "$w/committed" "$current" || cmp_status=$?
 case "$cmp_status" in 0);;1)status=1;break;;*)exit 2;;esac
done < "$w/subjects"
sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || exit 2
cmp -s "$w/provided" "$w/after" || exit 2
finished=1
exit "$status"
