#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-required-symbol-purpose-test.sh -- verify a direct x86_64 Mach-O caller and the linked bytes of its selected archive provider.
set -eu
LC_ALL=C;export LC_ALL
blocked() { printf 'required-symbol-purpose: %s\n' "$1" >&2;exit 2; }
case "$#:${1:-}" in
  8:--readers) reader=$2;ar=$3;shift 3;;
  6:*) prefix=$(CDPATH='' cd "$1" && pwd -P) || blocked 'cannot resolve the pinned LLVM tool prefix'
    reader=$prefix/bin/llvm-objdump;ar=$prefix/bin/llvm-ar;shift;;
  *) blocked 'usage: required-symbol-purpose.sh CLANG22_PREFIX BINARY CALLER SYMBOL ARCHIVE MEMBER';;
esac
binary=$1;caller=$2;symbol=$3;archive=$4;member=$5
case "$binary" in /*);;*)binary=$PWD/$binary;;esac
case "$archive" in /*);;*)archive=$PWD/$archive;;esac
for name in "$caller" "$symbol" "$member";do
  case "$name" in ''|-*|*[!A-Za-z0-9_.$+-]*)blocked 'unsupported symbol or archive member name';;esac
done
for input in "$binary" "$archive";do
  [ -f "$input" ] && [ ! -L "$input" ] || blocked 'select physical binary and archive files'
done
[ -x "$reader" ] && [ -x "$ar" ] || blocked 'the pinned LLVM disassembler or archive reader is missing'
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/required-symbol-purpose.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat < "$binary" > "$w/program" && cat < "$archive" > "$w/provider.a" || blocked 'could not freeze the input bytes'
"$reader" --macho --private-header "$w/program" > "$w/image" &&
  awk '$1=="MH_MAGIC_64" && $2=="X86_64" && $5~/^(EXECUTE|DYLIB|BUNDLE)$/ {seen++} END {exit seen!=1}' "$w/image" ||
  blocked 'the selected binary must be a linked x86_64 Mach-O image'
"$ar" t "$w/provider.a" > "$w/members" &&
  awk -v member="$member" '$0==member {n++} END {exit n!=1}' "$w/members" ||
  blocked 'the archive must contain exactly one member of that name'
"$ar" p "$w/provider.a" "$member" > "$w/member.o" &&
  "$reader" --macho --private-header "$w/member.o" > "$w/object" &&
  awk '$1=="MH_MAGIC_64" && $2=="X86_64" && $5=="OBJECT" {seen++} END {exit seen!=1}' "$w/object" ||
  blocked 'the archive member must be an x86_64 Mach-O object'
disassemble() { "$reader" "--disassemble-symbols=$2" --disassemble-zeroes --symbolize-operands "$1"; }
disassemble "$w/program" "$caller" > "$w/caller" &&
disassemble "$w/program" "$symbol" > "$w/linked" &&
disassemble "$w/member.o" "$symbol" > "$w/original" &&
"$reader" --macho --reloc "$w/member.o" > "$w/relocations" &&
"$reader" --full-contents --section=__cstring "$w/member.o" > "$w/original-cstring" 2> "$w/original-cstring-error" &&
"$reader" --full-contents --section=__cstring "$w/program" > "$w/linked-cstring" 2> "$w/linked-cstring-error" &&
"$reader" --macho --section-headers "$w/member.o" > "$w/sections" ||
  blocked 'LLVM could not read a complete caller or provider body'
status=0
awk -v caller="$caller" -v required="$symbol" -f "$here/required-symbol-purpose.awk" \
  "$w/caller" "$w/linked" "$w/original" "$w/relocations" "$w/original-cstring" "$w/linked-cstring" "$w/sections" \
  > "$w/result" || status=$?
cmp -s "$binary" "$w/program" && cmp -s "$archive" "$w/provider.a" || blocked 'the binary or provider changed during measurement'
[ "$status" -eq 0 ] || exit "$status"
cat "$w/result"
printf 'archive member: %s\n' "$member"
for input in program provider.a;do
  hash=$(shasum -a 256 < "$w/$input") || blocked 'cannot digest the measured bytes'
  printf '%s SHA-256: %s\n' "$input" "${hash%% *}"
done
