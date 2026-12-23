#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "One libc++ per C++-ABI boundary" (QUEUE 357) --
#       artifact-facts.sh emits libcxx-image and libcxx-load facts for every C++ slice, and conformance's
#       libcxx-boundary check fails two images that each define libc++'s generic_category guard where one
#       links the other (A), a dylib that is not a libc++ carrying its own libc++ under a std:: API (B), and a
#       C++ image whose local symbols are gone, so the guard cannot be read (cannot-measure).
set -eu
unset GITHUB_REPOSITORY
here="$(cd "$(dirname "$0")" && pwd)"
AF="$here/../scripts/artifact-facts.sh"
S="$here/../scripts/check-artifact-conformance.sh"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/af-libcxx.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $*"; exit 1; }

S9="$(sh "$here/../scripts/fetch_sdk.sh")"
CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22")"
LIPO="$CL/bin/llvm-lipo"; OTOOL="$CL/bin/llvm-otool"; NM="$CL/bin/llvm-nm"
export LIPO OTOOL NM
mkdir -p "$w/src/bin" "$w/src/lib" "$w/dist"
cd "$w"
build() { "$CL/bin/clang" --no-default-config -Wno-unused-command-line-argument -fuse-ld=lld --ld-path="$CL/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$S9" "$@"; }

G='__attribute__((used)) static long _ZGVZNSt3__116generic_categoryEvE6helper;'
STD='void _ZN1a1fENSt3__112basic_stringIcEE(void) {}'
printf '%s\n%s\nvoid _ZNSt3__14coutE(void) {}\n' "$G" "$STD" > libcxx.c
build -dynamiclib -install_name @rpath/libc++.1.dylib libcxx.c -o src/lib/libc++.1.dylib
printf '%s\n%s\n' "$G" "$STD" > liba.c
build -dynamiclib -install_name @rpath/liba.dylib liba.c -o src/lib/liba.dylib
printf '%s\nvoid b(void) {}\n' "$G" > libb.c
printf '%s\n__attribute__((weak)) void _ZN1a1gENSt3__112basic_stringIcEE(void) {}\n' "$G" > libw.c
build -dynamiclib -install_name @rpath/libw.dylib libw.c -o src/lib/libw.dylib
build -dynamiclib -install_name @rpath/libb.dylib libb.c -o src/lib/libb.dylib
printf '%s\nvoid _ZN1a1fENSt3__112basic_stringIcEE(void);\nint main(void) { _ZN1a1fENSt3__112basic_stringIcEE(); return 0; }\n' "$G" > usesa.c
build usesa.c src/lib/liba.dylib -o src/bin/usesa
printf '%s\nint main(void) { return 0; }\n' "$G" > solo.c
build solo.c -o src/bin/solo
printf 'static int k(void) { return 1; }\nvoid _ZN1a1fENSt3__112basic_stringIcEE(void);\nint main(void) { _ZN1a1fENSt3__112basic_stringIcEE(); return k(); }\n' > shared.c
build shared.c src/lib/liba.dylib -o src/bin/shared
printf 'static int k(void) { return 1; }\nvoid _ZNSt3__14coutE(void);\nint main(void) { _ZNSt3__14coutE(); return k(); }\n' > plaincxx.c
build plaincxx.c src/lib/libc++.1.dylib -o src/bin/plaincxx
printf 'static int k(void) { return 1; }\nvoid _ZNSt3__14coutE(void);\nvoid s(void) { k(); _ZNSt3__14coutE(); }\n' > stripped.c
build -dynamiclib -install_name @rpath/libstripped.dylib -Wl,-x stripped.c src/lib/libc++.1.dylib -o src/lib/libstripped.dylib
printf 'void _ZN1a1fENSt3__112basic_stringIcEE(void);\nint main(void) { _ZN1a1fENSt3__112basic_stringIcEE(); return 0; }\n' > strippeda.c
build -Wl,-x strippeda.c src/lib/liba.dylib -o src/bin/strippeda
mkdir -p stubs
printf 'void _ZNSt3__14coutE(void) {}\n' > oslib.c
build -dynamiclib -install_name /usr/lib/libc++.1.dylib oslib.c -o stubs/oslibcxx.dylib
build -dynamiclib -install_name /usr/local/mavergreen/other/lib/libother.dylib oslib.c -o stubs/libother.dylib
printf 'void _ZNSt3__14coutE(void);\nint main(void) { _ZNSt3__14coutE(); return 0; }\n' > strippedos.c
build -Wl,-x strippedos.c stubs/oslibcxx.dylib -o src/bin/strippedos
build -Wl,-x strippedos.c stubs/libother.dylib -o src/bin/strippedfam
printf 'int main(void) { return 0; }\n' > c.c
build c.c -o src/bin/c

( cd src && tar -czf "$w/dist/t-1.0.0-mavericks.1.tgz" bin lib ) || exit 1
facts="$(MAVERGREEN_RELEASES="file://$w/no-releases" MAVERGREEN_PKG_CACHE="$w/no-cache" sh "$AF" "$w/dist" 1.0.0-mavericks.1 "$w" 2>"$w/err")" \
  || fail "artifact-facts failed: $(cat "$w/err")"
has() { printf '%s\n' "$facts" | grep -qxF "$1" || fail "$2 -- want '$1' in: $(printf '%s\n' "$facts" | grep '^libcxx-')"; }
lacks() { printf '%s\n' "$facts" | grep -q "$1" && fail "$2 -- got: $(printf '%s\n' "$facts" | grep "$1")"; return 0; }
T=t-1.0.0-mavericks.1.tgz

has "libcxx-image $T lib/liba.dylib x86_64 DYLIB @rpath/liba.dylib guard 1 symtab" "a dylib defining the guard with a std:: API"
has "libcxx-image $T lib/libc++.1.dylib x86_64 DYLIB @rpath/libc++.1.dylib guard 2 symtab" "a libc++ is an image like any other"
has "libcxx-image $T lib/libb.dylib x86_64 DYLIB @rpath/libb.dylib guard 0 symtab" "a guard with no std:: API"
has "libcxx-image $T lib/libw.dylib x86_64 DYLIB @rpath/libw.dylib guard 0 symtab" "a weak std:: export (a template instantiation, typeinfo) is no API"
has "libcxx-image $T bin/usesa x86_64 EXECUTE - guard 0 symtab" "a program with its own guard"
has "libcxx-load $T bin/usesa x86_64 @rpath/liba.dylib" "a C++ image's loads"
has "libcxx-image $T bin/shared x86_64 EXECUTE - no-guard 0 symtab" "a program that imports its std:: symbols"
has "libcxx-image $T lib/libstripped.dylib x86_64 DYLIB @rpath/libstripped.dylib no-guard 0 no-symtab" "a C++ dylib with no local symbols"
has "libcxx-image $T bin/strippeda x86_64 EXECUTE - no-guard 0 no-symtab" "a C++ program with no local symbols"
lacks "^libcxx-image $T bin/c " "a C program is not a C++ image"
lacks "^libcxx-load $T lib/liba.dylib .*liba.dylib" "a dylib's own install name is not a load"
has end-of-facts "a run that read every Mach-O ends its stream"

out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" && fail "a release carrying these fails conformance: $out"
want() { printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -qF "$1" || fail "$2 -- want '$1' in: $(printf '%s\n' "$out" | grep libcxx-boundary)"; }
never() { printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -qF "$1" && fail "$2 -- got: $(printf '%s\n' "$out" | grep libcxx-boundary | grep -F "$1")"; return 0; }
want "bin/usesa (x86_64) and lib/liba.dylib each define" "A: two images with their own libc++, one linking the other"
want "lib/liba.dylib (x86_64), which exports 1 std:: symbol" "B: a dylib carrying its own libc++ under a std:: API"
never "lib/libc++.1.dylib (x86_64), which exports" "B: a libc++ is the one image that may"
never "lib/libb.dylib" "a guard with no std:: API that nothing links passes"
never "lib/libw.dylib" "a library whose only std:: exports are weak passes (paseo's node-pty pty.node, 2026-12-23)"
never "bin/solo" "a program with its own libc++ that links nothing passes"
never "bin/shared" "a program that binds its std:: symbols from the dylib passes"
never "bin/plaincxx" "a program on the shared libc++ passes"
want "lib/libstripped.dylib (x86_64), which is C++ with no local symbols" "cannot-measure: a stripped C++ dylib fails"
want "bin/strippeda (x86_64), which is C++ with no local symbols" "cannot-measure: a stripped C++ program that loads a C++ dylib it ships fails"
never "bin/strippedos" "an executable that links only OS libraries has no boundary, stripped or not"
want "bin/strippedfam (x86_64), which is C++ with no local symbols" "cannot-measure: a stripped C++ program that links another family product's library fails"
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: checked 12 C++ slices' || fail "the check says how many C++ slices it read: $out"

printf '# t\n\n## Conformance deviations\n- libcxx-boundary:lib/liba.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:bin/usesa: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libstripped.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:bin/strippeda: fixture; exit: keep local symbols\n- libcxx-boundary:bin/strippedfam: fixture; exit: keep local symbols\n' > "$w/INGREDIENTS.md"
facts="$(MAVERGREEN_RELEASES="file://$w/no-releases" MAVERGREEN_PKG_CACHE="$w/no-cache" sh "$AF" "$w/dist" 1.0.0-mavericks.1 "$w" 2>"$w/err")" \
  || fail "artifact-facts failed: $(cat "$w/err")"
out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -v -e ': checked ' -e ': DECLARED DEVIATION ' && fail "declared paths pass: $out"
GF='libcxx-image t.pkg usr/local/mavergreen/clang22/lib/libclang-cpp.dylib x86_64 DYLIB @rpath/libclang-cpp.dylib guard 1965 symtab'
base="$(printf '%s\n' "$facts" | grep -v -e '^libcxx-' -e '^end-of-facts$')"
out="$(printf '%s\nrepository Mavergreen/clang-22\n%s\nend-of-facts\n' "$base" "$GF" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^::warning::conformance: libcxx-boundary: .*libclang-cpp.dylib.*(grandfathered: libcxx-boundary clang-22 usr/local/mavergreen/clang22/lib/libclang-cpp.dylib)' \
  || fail "clang22's libclang-cpp.dylib is grandfathered for clang-22 and warns: $out"
out="$(printf '%s\nrepository Mavergreen/other\n%s\nend-of-facts\n' "$base" "$GF" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libclang-cpp.dylib' || fail "the grandfather line is clang-22's alone: $out"

echo "PASS: artifact-facts-libcxx"
