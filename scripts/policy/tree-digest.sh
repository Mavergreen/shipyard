#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-tree-snapshot-test.sh -- shipyard-tree/v1 binds every regular file and symlink without following links.
set -eu
mode=tree; snapshot=; prefix=
if [ $# = 4 ] && [ "$1" = --snapshot ] && [ "$3" = --prefix ]; then mode=snapshot; snapshot=$2; prefix=$4
else [ $# = 1 ] || exit 2; fi
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-tree-digest.XXXXXX")"; finished=0
trap 'rc=$?; rm -rf "$w"; [ "$finished" = 1 ] || exit 2; exit "$rc"' EXIT
if [ "$mode" = tree ]; then
  sh "$SELF/snapshot.sh" --tree --root "$1" --out "$w/snapshot" || exit 2
else
  sh "$SELF/format.sh" validate "$snapshot" || exit 2
  encoded="$(printf '%s/' "$prefix" | sh "$SELF/format.sh" encode)" || exit 2
  printf 'schema\tshipyard-policy/v1\n' > "$w/snapshot"
  LC_ALL=C awk -F '\t' -v p="$encoded" 'BEGIN {OFS="\t"} $1=="subject" && index($2,p)==1 {$2=substr($2,length(p)+1); print}' "$snapshot" >> "$w/snapshot" || exit 2
  count="$(awk 'END {print NR-1}' "$w/snapshot")"
  [ "$count" != 0 ] || exit 2
  printf 'end\t%s\n' "$count" >> "$w/snapshot"
  sh "$SELF/format.sh" validate "$w/snapshot" || exit 2
fi
printf 'schema\tshipyard-tree/v1\n' > "$w/content"
LC_ALL=C awk -F '\t' '$1=="subject" {printf "%s\t%s\t%s\t%s\t%s\n",$2,$3,$4,$5,$6}' "$w/snapshot" >> "$w/content" || exit 2
shasum -a 256 "$w/content" > "$w/digest" || exit 2
read -r digest rest < "$w/digest" || exit 2
[ "${#digest}" = 64 ] || exit 2
case "$digest" in *[!a-f0-9]*) exit 2 ;; esac
printf '%s\n' "$digest"
finished=1
