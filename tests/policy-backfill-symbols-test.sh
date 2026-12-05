#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/check-backfill-symbols.sh -- compare exact external definitions in real Mach-O static libraries by architecture.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-backfill.XXXXXX"); trap 'rm -rf "$w"' EXIT
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
NM="$cl/bin/llvm-nm"; OTOOL="$cl/bin/llvm-otool"; LIPO="$cl/bin/llvm-lipo"; export NM OTOOL LIPO
archive() {
  name=$1; target=$2; code=$3
  printf '%s\n' "$code" > "$w/$name.c"
  "$cl/bin/clang" --no-default-config --target="$target" -c "$w/$name.c" -o "$w/$name.o"
  "$cl/bin/llvm-ar" rcs "$w/$name.a" "$w/$name.o"
}
run() {
  want=$1; left=$2; right=$3
  rc=0
  sh "$here/scripts/policy/check-backfill-symbols.sh" "$left" "$right" > "$w/out" 2> "$w/err" || rc=$?
  if [ "$rc" != "$want" ]; then
    cat "$w/out" "$w/err"
    printf 'FAIL: duplicate backfill check returned %s, expected %s\n' "$rc" "$want"
    exit 1
  fi
}
archive upstream x86_64-apple-macos10.9 'int family_backfill(void) { return 1; }'
archive local x86_64-apple-macos10.9 'int family_backfill(void) { return 2; }'
archive importer x86_64-apple-macos10.9 'int family_backfill(void); int call_backfill(void) { return family_backfill(); }'
# platform: the native Mavericks compiler builds x86 slices. Linux can exercise arm64.
secondary=arm64; secondary_target=arm64-apple-macos11.0
if ! "$cl/bin/clang" --no-default-config --print-targets | grep -q 'aarch64'; then
  secondary=i386; secondary_target=i386-apple-macos10.9
fi
archive secondary "$secondary_target" 'int family_backfill(void) { return 2; }'
archive secondary_other "$secondary_target" 'int second_arch_only(void) { return 3; }'
run 1 "$w/upstream.a" "$w/local.a"
grep -qF 'x86_64 _family_backfill' "$w/err"
test -s "$w/err" && test ! -s "$w/out"
run 0 "$w/upstream.a" "$w/importer.a"
run 0 "$w/upstream.a" "$w/secondary.a"
"$LIPO" -create "$w/upstream.a" "$w/secondary_other.a" -output "$w/upstream-universal.a"
"$LIPO" -create "$w/importer.a" "$w/secondary_other.a" -output "$w/family-universal.a"
run 1 "$w/upstream-universal.a" "$w/family-universal.a"
grep -qF "$secondary _second_arch_only" "$w/err"
if grep -qF '_family_backfill' "$w/err"; then exit 1; fi
run 2 "$w/upstream.a" "$w/upstream.o"
run 2 "$w/missing.a" "$w/local.a"
printf 'unmeasured text member\n' > "$w/unmeasured"
"$cl/bin/llvm-ar" rcs "$w/mixed.a" "$w/importer.o" "$w/unmeasured"
run 2 "$w/upstream.a" "$w/mixed.a"
printf 'PASS: policy-backfill-symbols\n'
