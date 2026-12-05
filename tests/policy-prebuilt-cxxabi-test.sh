#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-prebuilt-cxxabi.sh -- reject a prebuilt archive's visible and hidden C++ runtime definitions, before linking.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/prebuilt-cxxabi-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
prefix=${SHIPYARD_CLANG_TEST_PREFIX:-$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")}
cc=$prefix/bin/clang
AR=$prefix/bin/llvm-ar
NM=$prefix/bin/llvm-nm
OTOOL=$prefix/bin/llvm-otool
LIPO=$prefix/bin/llvm-lipo
export AR NM OTOOL LIPO
cat > "$w/clean.c" <<'C'
extern void __cxa_throw(void);
void call_runtime(void) { __cxa_throw(); }
C
cat > "$w/own.c" <<'C'
void __cxa_throw(void) {}
__attribute__((visibility("hidden"))) void __gxx_personality_v0(void) {}
C
for name in clean own;do
  "$cc" --no-default-config --target=x86_64-apple-macos10.9 -O0 -c "$w/$name.c" -o "$w/$name.o"
done
"$AR" rcs "$w/clean.a" "$w/clean.o"
"$AR" rcs "$w/own.a" "$w/clean.o" "$w/own.o"
gzip -c "$w/own.a" > "$w/own.a.gz"
check() {
  expected=$1;input=$2;needle=$3
  rc=0;sh "$here/scripts/check-prebuilt-cxxabi.sh" "$input" > "$w/out" 2> "$w/error" || rc=$?
  if [ "$rc" -ne "$expected" ] || ! grep -Fq "$needle" "$w/out" "$w/error";then
    cat "$w/out" "$w/error" >&2
    printf 'FAIL: archive %s returned %s, want %s\n' "$input" "$rc" "$expected" >&2
    exit 1
  fi
}
check 0 "$w/clean.a" 'archive SHA-256'
check 1 "$w/own.a" '___cxa_throw visible'
grep -Fq '___gxx_personality_v0 hidden' "$w/error"
check 1 "$w/own.a.gz" '___cxa_throw visible'
check 2 "$w/clean.o" 'regular Mach-O archive'
"$cc" --no-default-config --target=x86_64-apple-macos10.9 -emit-llvm -c "$w/clean.c" -o "$w/unmeasured.bc"
"$AR" rcs "$w/unmeasured.a" "$w/clean.o" "$w/unmeasured.bc"
check 2 "$w/unmeasured.a" 'bitcode member'
printf 'PASS: policy-prebuilt-cxxabi\n'
