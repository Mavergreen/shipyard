#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-retired-lines-test.sh -- source-bound root layout checks do not execute recipes or follow directory aliases.
set -eu
[ $# -gt 0 ] && [ "$1" = retired-lines-dir ] || exit 2
id=$1;shift
root=;snapshot=;kind=auto
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
case "$kind" in auto|product|non-product);;*)exit 2;;esac
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-layout.XXXXXX");finished=0
trap 'rc=$?;rm -rf "$w";if [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$snapshot" "$w/source";: > "$w/results"
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() { printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")" >> "$w/results"; }
classify() {
 if [ -L "$root/lines" ];then printf 'symlink\n'
 elif [ -d "$root/lines" ];then printf 'directory\n'
 elif [ -f "$root/lines" ];then printf 'file\n'
 elif [ -e "$root/lines" ];then printf 'unsupported\n'
 else printf 'absent\n';fi
}
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$w/source")
current() {
 case "$mode" in
  git)sh "$SELF/snapshot.sh" --root "$root" --out "$w/current-$1";;
  export)sh "$SELF/snapshot.sh" --root "$root" --export-manifest "$w/source" --out "$w/current-$1";;
  *)return 2;;
 esac
}
before=$(classify)
if [ "$kind" = non-product ];then
 result not-applicable . 'explicit non-product context has no family line layout contract' '-'
elif ! current before || ! cmp -s "$w/source" "$w/current-before";then
 result blocked . 'source snapshot is unavailable or changed' 'inspect a fresh complete source snapshot'
else
 case "$before" in
  directory)result fail lines 'root lines/ is the retired per-line layout' 'use one repository per independently supported line';;
  symlink)result blocked lines 'the root lines symlink has no source-bound directory type' 'remove the alias and use one repository per line';;
  unsupported)result blocked lines 'the root lines path has an unsupported filesystem type' 'restore supported source layout';;
  absent|file)result pass lines 'no root lines directory exists' '-';;
  *)exit 2;;
 esac
 # spec: tests/policy-retired-lines-test.sh -- Git cannot represent empty directories, so compare both the source frame and root type witness.
 if ! current after || ! cmp -s "$w/source" "$w/current-after" || [ "$before" != "$(classify)" ];then
  result blocked . 'source or root layout changed during inspection' 'inspect a fresh complete source snapshot'
 fi
fi
printf 'schema\tshipyard-policy/v1\n'
cat "$w/results"
printf 'end\t%s\n' "$(awk 'END{print NR}' "$w/results")"
finished=1
