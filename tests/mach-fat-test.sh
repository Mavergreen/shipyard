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
    "12 15 armv7m" "12 16 armv7em" "12 17 armv8m.main" "12 19 armv8.1m.main" "18 0 ppc" "12 0 arm" \
    "12 18 armv8m.base" "99 4 99:4" "16777234 0 ppc64" "16777234 100 ppc970-64" "16777228 1 arm64" \
    "16777228 3 arm64.x1" "16777228 12 arm64e.x1" "12 7 armv5" "12 8 xscale" "12 10 armv7f" "12 13 12:13" \
    "12 20 12:20" "18 2 18:2" "18 10 ppc7400" "18 100 ppc970" "7 4 i486" "7 132 i486SX" "7 5 pentium" \
    "7 22 pentpro" "7 10 pentium4" "6 1 m68k" "255 2 veo" "16777223 4 16777223:4"; do
  set -- $c
  got="$(shipyard_mach_arch_name "$1" "$2")"
  [ "$got" = "$3" ] || fail "cputype $1 subtype $2 is '$got', want '$3'"
done
# spec: scripts/lib/mach-nm.sh shipyard_mach_arch_name -- macOS 27 lipo's names, else cctools-1035.1.102 libstuff/arch.c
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

# spec: scripts/lib/mach-nm.sh shipyard_fat_slices -- a 4-byte-aligned slice crossing a 64 KiB boundary, and one
#       ending before the next boundary, are cut in their two dd parts byte for byte
thin32 12 9 "$w/big.o"; awk 'BEGIN { for (i = 0; i < 9000; i++) printf "%07d\n", i }' >> "$w/big.o"
thin32 12 16 "$w/small.o"
bn=$(wc -c < "$w/big.o" | tr -d ' '); sn=$(wc -c < "$w/small.o" | tr -d ' ')
so=$(( (48 + 4 + bn + 3) / 4 * 4 + 4 ))
{ be32 3405691582; be32 2; be32 12; be32 9; be32 52; be32 "$bn"; be32 2; be32 12; be32 16; be32 "$so"; be32 "$sn"; be32 2; printf 'pad!'; } > "$w/odd.o"
cat "$w/big.o" >> "$w/odd.o"; head -c $(( so - 52 - bn )) /dev/zero >> "$w/odd.o"; cat "$w/small.o" >> "$w/odd.o"
mkdir "$w/cutodd"
shipyard_fat_slices "$w/odd.o" "$w/cutodd" > "$w/out" 2> "$w/err" || fail "slices at 4-byte-aligned offsets: exit $?: $(cat "$w/err")"
[ "$(cut -f1 "$w/out" | tr '\n' ' ')" = "armv7 armv7em " ] || fail "slices at 4-byte-aligned offsets: $(cat "$w/out")"
cmp -s "$w/cutodd/slice.0" "$w/big.o" || fail "a $bn-byte slice at offset 52, across a 64 KiB boundary, is not big.o's bytes"
cmp -s "$w/cutodd/slice.1" "$w/small.o" || fail "a $sn-byte slice at offset $so is not small.o's bytes"
echo "ok: slices at 4-byte-aligned offsets, across and short of a 64 KiB boundary"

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
pad() { head -c $(( $2 - $(wc -c < "$1") )) /dev/zero >> "$1"; }  # $1 file, $2 the size to pad it to
{ be32 3405691582; be32 1; be32 12; be32 14; be32 4096; be32 0; be32 12; } > "$w/empty.o"; pad "$w/empty.o" 8192
refused "a slice of no bytes" "$w/empty.o" "is empty"
{ be32 3405691582; be32 1; be32 12; be32 14; be32 8; be32 100; be32 0; } > "$w/inhdr.o"; pad "$w/inhdr.o" 8192
refused "a slice inside the fat header" "$w/inhdr.o" "overlaps the fat header"
{ be32 3405691582; be32 2; be32 12; be32 14; be32 4096; be32 100; be32 0; be32 12; be32 15; be32 4150; be32 100; be32 0; } > "$w/lap.o"; pad "$w/lap.o" 8192
refused "two slices sharing bytes" "$w/lap.o" "overlaps slice 0"
echo "ok: a malformed fat header fails, naming why, and prints no slice"
echo "PASS: mach-fat"
