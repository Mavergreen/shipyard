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
  "$prefix/bin/ld64.lld" -arch x86_64 -platform_version macos 10.9 10.9 -e _main \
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

cat > "$w/caller.c" <<'C'
extern int clock_gettime_probe(void) __asm__("_clock_gettime");
int walltime_probe(void) __asm__("_runtime.walltime_trampoline.abi0");
int walltime_probe(void) { return clock_gettime_probe(); }
int main(void) { return walltime_probe(); }
C
cat > "$w/provider.c" <<'C'
int clock_gettime_probe(void) __asm__("_clock_gettime");
int clock_gettime_probe(void) { return 37; }
C
fixture
tree=$w/volume/usr/local/mavergreen/go127
mkdir -p "$tree/bin" "$tree/lib"
cp "$w/program" "$tree/bin/go"
cp "$w/program" "$tree/bin/gofmt"
cp "$w/provider.a" "$tree/lib/librecaulk.a"
route=$here/scripts/policy/go-required-symbol-purpose.sh
set -- "$prefix/bin/llvm-objdump" "$prefix/bin/llvm-nm" "$ar" "$w/volume"
sh "$route" "$@" > "$w/route"
grep -Fxq 'bin/go pass' "$w/route"
grep -Fxq 'bin/gofmt pass' "$w/route"
rm "$tree/bin/gofmt"
rc=0;sh "$route" "$@" > "$w/route" 2> "$w/err" || rc=$?
[ "$rc" -eq 1 ] && grep -Fxq 'bin/gofmt missing' "$w/route"

mkdir "$w/dist" "$w/repo"
cp "$w/program" "$tree/bin/gofmt"
version=1.27.4-mavericks.33
pkg=golang-$version.pkg
sh "$here/scripts/stage_product.sh" --stage "$w/volume" --product go127 --name 'Native Go fixture' \
  --version "$version" --scripts-out "$w/scripts" > "$w/stage.log" 2>&1
collect_package() {
  rm -f "$w/dist/$pkg"
  sh "$here/scripts/build_component_pkg.sh" --root "$w/volume" --identifier dev.mavergreen.golang.go127 \
    --version "$version" --install-location / --scripts "$w/scripts" --out "$w/dist/$pkg" > "$w/package.log" 2>&1
  OBJDUMP="$prefix/bin/llvm-objdump" AR="$ar" NM="$prefix/bin/llvm-nm" OTOOL="$prefix/bin/llvm-otool" \
    LIPO="$prefix/bin/llvm-lipo" sh "$here/scripts/artifact-facts.sh" "$w/dist" "$version" "$w/repo" > "$w/facts"
  rm -f "$w/report"
  rc=0;sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/report" \
    < "$w/facts" > "$w/conformance.log" 2>&1 || rc=$?
  [ "$rc" -lt 2 ] || { cat "$w/conformance.log" >&2;exit 1; }
}
collect_package
grep -Fxq "required-symbol-purpose $pkg pass -" "$w/facts"
awk -F '\t' '$1=="result" && $2=="required-symbol-purpose" && $3=="pass" {seen++} END {exit seen!=1}' "$w/report"
printf 'artifact\tnative\tpackage\t%s\tx86_64\t644\t-\n' "$pkg" > "$w/inventory"
coverage=$here/scripts/policy/artifact-fact-coverage.awk
awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/facts"
awk '$1!="required-symbol-purpose"' "$w/facts" > "$w/no-purpose"
if awk -F '\t' -f "$coverage" "$w/inventory" FS=' ' "$w/no-purpose";then
  echo 'FAIL: native Go measurement accepted no required-symbol-purpose' >&2
  exit 1
fi
rm "$tree/bin/gofmt"
collect_package
grep -Fxq "required-symbol-purpose $pkg fail bin/gofmt%20missing" "$w/facts"
awk -F '\t' '$1=="result" && $2=="required-symbol-purpose" && $3=="fail" {seen++} END {exit seen!=1}' "$w/report"
printf 'PASS: policy-required-symbol-purpose\n'
