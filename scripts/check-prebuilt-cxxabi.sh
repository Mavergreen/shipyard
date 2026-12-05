#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-prebuilt-cxxabi-test.sh -- inspect the exact vendor archive before it is linked.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'prebuilt-cxxabi: %s\n' "$1" >&2;exit 2; }
[ "$#" -eq 1 ] || blocked 'usage: check-prebuilt-cxxabi.sh ARCHIVE'
case "$1" in /*)input=$1;;*)input=$PWD/$1;;esac
[ -f "$input" ] && [ ! -L "$input" ] || blocked 'select a physical regular Mach-O archive'
w=$(mktemp -d "${TMPDIR:-/tmp}/prebuilt-cxxabi.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat < "$input" > "$w/input" || blocked 'cannot freeze the archive bytes'
magic=$(od -An -tx1 -N2 "$w/input" | tr -d ' \n')
if [ "$magic" = 1f8b ];then
  gzip -dc "$w/input" > "$w/archive" || blocked 'cannot unpack the gzip archive'
else
  mv "$w/input" "$w/archive"
fi
[ "$(dd if="$w/archive" bs=8 count=1 2>/dev/null)" = '!<arch>' ] ||
  blocked 'select a regular Mach-O archive before linking'
sh "$SELF/macho-cxxabi.sh" "$w/archive" > "$w/facts" 2> "$w/error" ||
  { cat "$w/error" >&2;blocked 'cannot complete the Mach-O archive symbol scan'; }
awk '$2=="defines" {print $1,$3,$4;next} $2!="loads" {bad=1} END{exit bad ? 2 : 0}' "$w/facts" > "$w/definitions" ||
  blocked 'cannot interpret the defined runtime symbols'
measured=$w/archive
[ "$magic" != 1f8b ] || measured=$w/input
cmp -s "$input" "$measured" || blocked 'the archive changed during measurement'
if [ -s "$w/definitions" ];then
  printf 'prebuilt-cxxabi: %s defines C++ runtime machinery\n' "$input" >&2
  sed 's/^/  /' "$w/definitions" >&2
  printf 'prebuilt-cxxabi: strip the runtime members or rebuild against the family runtime\n' >&2
  exit 1
fi
digest=$(shasum -a 256 < "$measured") || blocked 'cannot digest the archive'
printf 'archive SHA-256: %s\n' "${digest%% *}"
