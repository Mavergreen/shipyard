#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/required-symbol-purpose.sh -- distinguish a real call to the selected provider from an unused or alternate definition.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/required-symbol-purpose.XXXXXX")
trap 'rm -rf "$w"' EXIT
prefix=${SHIPYARD_CLANG_TEST_PREFIX:-$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")}
cc=$prefix/bin/clang
ar=$prefix/bin/llvm-ar
cat > "$w/caller.c" <<'C'
extern int provider(void);
int main(void) { return provider(); }
int unused(void) { return 0; }
C
printf '%s\n' 'int provider(void) { return 37; }' > "$w/provider.c"
printf '%s\n' 'int provider(void) { return 91; }' > "$w/alternate.c"
new_object() {
  "$cc" --no-default-config --target=x86_64-apple-macos10.9 -O0 -c "$w/$1.c" -o "$w/$1.o"
}
fixture() {
  new_object caller
  new_object provider
  new_object alternate
  "$ar" rcs "$w/provider.a" "$w/provider.o"
  "$ar" rcs "$w/alternate.a" "$w/alternate.o"
  "$cc" --no-default-config --target=x86_64-apple-macos10.9 "-fuse-ld=$prefix/bin/ld64.lld" -nostdlib -Wl,-e,_main \
    "$w/caller.o" "$w/provider.a" -o "$w/program"
}
check() {
  wanted=$1; caller=$2; archive=$3; member=$4; why=$5
  rc=0
  sh "$here/scripts/policy/required-symbol-purpose.sh" "$prefix" "$w/program" \
    "$caller" _provider "$archive" "$member" > "$w/out" 2> "$w/err" || rc=$?
  if [ "$rc" -ne "$wanted" ] || ! grep -Fq "$why" "$w/out" "$w/err";then
    cat "$w/out" "$w/err" >&2
    printf 'FAIL: caller %s, status %s, want %s\n' "$caller" "$rc" "$wanted" >&2
    exit 1
  fi
}
fixture
check 0 _main "$w/provider.a" provider.o 'calls _provider'
check 1 _unused "$w/provider.a" provider.o 'has no direct call'
check 1 _main "$w/alternate.a" alternate.o 'linked definition differs'
check 2 _main "$w/provider.a" absent.o 'exactly one member'
cat > "$w/caller.c" <<'C'
extern const char *provider(void);
int main(void) { return provider()[0]; }
C
printf '%s\n' 'const char *provider(void) { return "thirty-seven"; }' > "$w/provider.c"
printf '%s\n' 'const char *provider(void) { return "ninety-one"; }' > "$w/alternate.c"
fixture
check 0 _main "$w/provider.a" provider.o 'calls _provider'
check 1 _main "$w/alternate.a" alternate.o 'relocated provider string differs'
printf 'PASS: policy-required-symbol-purpose\n'
