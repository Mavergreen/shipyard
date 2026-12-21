#!/bin/sh
# platform: host-agnostic
#   usage: mach-fat-test.sh
#          scripts/lib/mach-nm.sh's shipyard_mach_arch_name (one cputype:subtype table, Apple lipo's
#          spelling, a literal "cputype:subtype" for anything else) and shipyard_fat_slices (a fat file's
#          slices, read from its own header and cut with dd, 32- and 64-bit headers alike, a malformed
#          header refused), on fixtures written byte by byte (tests/lib/fat-fixtures.sh).
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Seam hosts" -- llvm-lipo cannot
#       name every slice (ARMv8-M Mainline, subtype 17, is "unknown(12,17)" and no -thin name selects it),
#       so no reader may depend on lipo's names to cut one: swift's 6.4.3 upstream pkg carries such files.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/../scripts/lib/mach-nm.sh"
. "$here/lib/fat-fixtures.sh"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/mach-fat.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: mach-fat: $*"; exit 1; }

for c in "7 3 i386" "16777223 3 x86_64" "16777223 2147483651 x86_64" "16777223 8 x86_64h" "16777228 0 arm64" \
    "16777228 2 arm64e" "16777228 2147483650 arm64e" "33554444 1 arm64_32" "12 9 armv7" "12 14 armv6m" \
    "12 15 armv7m" "12 16 armv7em" "12 17 armv8m.main" "12 19 armv8.1m.main" "18 0 ppc" "12 0 12:0" \
    "12 18 12:18" "99 4 99:4" "16777234 0 16777234:0"; do
  set -- $c
  got="$(shipyard_mach_arch_name "$1" "$2")"
  [ "$got" = "$3" ] || fail "cputype $1 subtype $2 is '$got', want '$3'"
done
echo "ok: one table, Apple lipo's names, a literal cputype:subtype otherwise"

for s in 14 15 16 17; do thin32 12 "$s" "$w/s$s.o"; done
mkfat 32 "$w/cm.o" "$w/s14.o" "$w/s15.o" "$w/s16.o" "$w/s17.o"
mkdir "$w/cut"
shipyard_fat_slices "$w/cm.o" "$w/cut" > "$w/out" 2> "$w/err" || fail "a 32-bit fat file of four Cortex-M slices: exit $?: $(cat "$w/err")"
[ "$(cut -f1 "$w/out" | tr '\n' ' ')" = "armv6m armv7m armv7em armv8m.main " ] || fail "the slices' names: $(cat "$w/out")"
n=14; while IFS="$(printf '\t')" read -r a p; do
  cmp -s "$p" "$w/s$n.o" || fail "slice $a is not the bytes of s$n.o"
  n=$((n + 1))
done < "$w/out"
echo "ok: a 32-bit fat header's slices, cut byte for byte"

thin64 16777223 3 "$w/x.o"; thin64 16777228 2 "$w/a.o"
mkfat 64 "$w/fat64.o" "$w/x.o" "$w/a.o"
mkdir "$w/cut64"
shipyard_fat_slices "$w/fat64.o" "$w/cut64" > "$w/out" 2> "$w/err" || fail "a 64-bit fat header: exit $?: $(cat "$w/err")"
[ "$(cut -f1 "$w/out" | tr '\n' ' ')" = "x86_64 arm64e " ] || fail "a 64-bit fat header's names: $(cat "$w/out")"
cmp -s "$(cut -f2 "$w/out" | sed -n 2p)" "$w/a.o" || fail "a 64-bit fat header's second slice is not a.o's bytes"
echo "ok: a 64-bit fat header (cafebabf)"

refused() {  # $1 = label, $2 = file, $3 = phrase stderr names
  mkdir -p "$w/r"; rc=0
  shipyard_fat_slices "$2" "$w/r" > "$w/out" 2> "$w/err" || rc=$?
  [ "$rc" -ne 0 ] || fail "$1: exit 0, want a failure: $(cat "$w/out")"
  [ ! -s "$w/out" ] || fail "$1: printed slices before failing: $(cat "$w/out")"
  grep -q -- "$3" "$w/err" || fail "$1: should say '$3': $(cat "$w/err")"
}
head -c 40 "$w/cm.o" > "$w/trunc.o"
refused "a header cut off inside its arch table" "$w/trunc.o" "truncated"
head -c 4200 "$w/cm.o" > "$w/short.o"
refused "a slice that runs past the end of the file" "$w/short.o" "past the end"
{ be32 3405691582; be32 0; } > "$w/zero.o"
refused "a fat header of no archs" "$w/zero.o" "nfat_arch 0"
{ be32 3405691582; be32 100000; } > "$w/huge.o"
refused "a fat header claiming 100000 archs" "$w/huge.o" "nfat_arch 100000"
refused "a thin file" "$w/s14.o" "not a fat file"
echo "ok: a malformed fat header fails, naming why, and prints no slice"
echo "PASS: mach-fat"
