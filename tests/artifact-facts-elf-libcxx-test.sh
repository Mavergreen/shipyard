#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "One libc++ per C++-ABI boundary" (QUEUE 380) --
#       artifact-facts.sh emits libcxx-image and libcxx-load facts for each ELF program of a host archive (elf-libcxx.sh),
#       and conformance's libcxx-boundary kinds judge them as they judge a pkg's Mach-O: A between two copies, B for a
#       library that is not a libc++ carrying one under a std:: API, M for one with no .symtab where a copy could cross
set -eu
unset GITHUB_REPOSITORY
here="$(cd "$(dirname "$0")" && pwd)"
AF="$here/../scripts/artifact-facts.sh"
S="$here/../scripts/check-artifact-conformance.sh"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/af-elf-libcxx.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT  # template: 10.9 BSD mktemp requires one
fail() { echo "FAIL: $*"; exit 1; }
CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22")"
NM="$CL/bin/llvm-nm"; READOBJ="$CL/bin/llvm-readobj"; LIPO="$CL/bin/llvm-lipo"; OTOOL="$CL/bin/llvm-otool"
export NM READOBJ LIPO OTOOL
cc() { "$CL/bin/clang" --no-default-config --target=x86_64-unknown-linux-gnu -fPIC -nostdlib -fuse-ld=lld "--ld-path=$CL/bin/ld.lld" "$@" "$w/local.c"; }
exe() { cc -Wl,-e,_start -Wl,--unresolved-symbols=ignore-all -Wl,--dynamic-linker=/lib64/ld-linux-x86-64.so.2 "$@"; }
R="opt/mavergreen/fleet"
mkdir -p "$w/src/$R/bin" "$w/src/$R/lib" "$w/stubs" "$w/dist"
cd "$w"
printf '__attribute__((used)) static int keep_local = 1;\n' > local.c
G='__attribute__((used, visibility("hidden"))) int guard __asm__("_ZGVZNSt3__116generic_categoryEvE6helper") = 0;'
API='void api(void) __asm__("_ZN1a1fENSt3__112basic_stringIcEE"); void api(void) {}'
USE='void use(void) __asm__("_ZNSt3__14coutE");'
printf 'int libc_stub;\n' > s.c
cc -shared -Wl,-soname,libc.so.6 s.c -o stubs/libc.so.6
cc -shared -Wl,-soname,libstdc++.so.6 s.c -o stubs/libstdc++.so.6
printf '%s\n%s\nvoid cout(void) __asm__("_ZNSt3__14coutE"); void cout(void) {}\n' "$G" "$API" > libcxx.c
cc -shared -Wl,-soname,libc++.so.1 libcxx.c -o "src/$R/lib/libc++.so.1"
printf '%s\n%s\n' "$G" "$API" > guard.c
cc -shared -Wl,-soname,libguard.so.1 guard.c stubs/libc.so.6 -o "src/$R/lib/libguard.so.1"
printf '%s\nint f(void) { use(); return 0; }\n' "$USE" > clean.c
cc -shared -Wl,-soname,libclean.so.1 clean.c "src/$R/lib/libc++.so.1" stubs/libc.so.6 -o "src/$R/lib/libclean.so.1"
cc -shared -Wl,-soname,libstripped.so.1 -Wl,--strip-all clean.c stubs/libc.so.6 -o "src/$R/lib/libstripped.so.1"
printf '%s\n%s\nvoid _start(void) { api(); }\n' "$G" 'void api(void) __asm__("_ZN1a1fENSt3__112basic_stringIcEE");' > usesguard.c
exe usesguard.c "src/$R/lib/libguard.so.1" -o "src/$R/bin/usesguard"
exe -pie usesguard.c "src/$R/lib/libguard.so.1" -o "src/$R/bin/pie"
printf '%s\nvoid _start(void) { use(); }\n' "$USE" > plain.c
exe -Wl,--strip-all plain.c stubs/libc.so.6 -o "src/$R/bin/stripos"
exe -Wl,--strip-all plain.c stubs/libstdc++.so.6 stubs/libc.so.6 -o "src/$R/bin/stripstdcxx"
exe -Wl,--strip-all plain.c "src/$R/lib/libclean.so.1" -o "src/$R/bin/stripfam"
# spec: scripts/check-artifact-conformance.sh "QUEUE 380" -- a host archive's Mach-O is 10.9 payload: its finding names libcxx22's fix
S9="$(sh "$here/../scripts/fetch_sdk.sh")"
mo() { "$CL/bin/clang" --no-default-config -Wno-unused-command-line-argument -fuse-ld=lld "--ld-path=$CL/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$S9" "$@"; }
printf '__attribute__((used)) static long _ZGVZNSt3__116generic_categoryEvE6helper;\nvoid _ZN1a1fENSt3__112basic_stringIcEE(void) {}\n' > mguard.c
mkdir -p "src/$R/lib/darwin"
mo -dynamiclib -install_name @rpath/libmguard.dylib mguard.c -o "src/$R/lib/darwin/libmguard.dylib"
A=fleet-1.0.0-linux-x86_64.tar.gz
( cd src && tar -czf "$w/dist/$A" opt ) || exit 1
facts="$(MAVERGREEN_RELEASES="file://$w/no-releases" MAVERGREEN_PKG_CACHE="$w/no-cache" sh "$AF" "$w/dist" 1.0.0 "$w" 2>"$w/err")" \
  || fail "artifact-facts failed: $(cat "$w/err")"
has() { printf '%s\n' "$facts" | grep -qxF "$1" || fail "$2 -- want '$1' in: $(printf '%s\n' "$facts" | grep '^libcxx-')"; }
lacks() { printf '%s\n' "$facts" | grep -q "$1" && fail "$2 -- got: $(printf '%s\n' "$facts" | grep "$1")"; return 0; }
has "libcxx-image $A $R/lib/libguard.so.1 x86_64 DYLIB libguard.so.1 guard 1 symtab" "a shared object with its own libc++ and a std:: API"
has "libcxx-image $A $R/bin/usesguard x86_64 EXECUTE - guard 0 symtab" "an ET_EXEC program is EXECUTE"
has "libcxx-image $A $R/bin/pie x86_64 EXECUTE - guard 0 symtab" "an ET_DYN with a PT_INTERP (a PIE) is EXECUTE"
has "libcxx-load $A $R/bin/usesguard x86_64 libguard.so.1" "a program's DT_NEEDED"
has "libcxx-image $A $R/lib/libstripped.so.1 x86_64 DYLIB libstripped.so.1 no-guard 0 no-symtab" "a stripped shared object"
has "libcxx-image $A $R/lib/libc++.so.1 x86_64 DYLIB libc++.so.1 guard 2 symtab" "a libc++ is an image like any other"
has end-of-facts "a run that read every ELF ends its stream"

out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" && fail "a host archive carrying these fails conformance: $out"
want() { printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -qF "$1" || fail "$2 -- want '$1' in: $(printf '%s\n' "$out" | grep libcxx-boundary)"; }
never() { printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -qF "$1" && fail "$2 -- got: $(printf '%s\n' "$out" | grep libcxx-boundary | grep -F "$1")"; return 0; }
want "$R/bin/usesguard (x86_64) and $R/lib/libguard.so.1 each carry their own copy of libc++" "A: a program with a copy NEEDs a library with one, by soname"
want "$R/lib/libguard.so.1 (x86_64), which exports 1 std:: symbol" "B: a shared object carrying its own libc++ under a std:: API"
printf '%s\n' "$out" | grep -F "$R/lib/libguard.so.1 (x86_64), which exports" | grep -qF "on one shared libc++.so.1" \
  || fail "a host archive's finding names the Linux fix, not libcxx22's libc++.1.dylib: $out"
printf '%s\n' "$out" | grep -F "$R/lib/darwin/libmguard.dylib (x86_64), which exports" | grep -qF "libcxx22's libc++.1.dylib" \
  || fail "a host archive's Mach-O payload keeps the 10.9 fix (review of 33f467a9): $out"
never "$R/lib/libc++.so.1 (x86_64), which exports" "B: a libc++.so is the one image that may"
want "$R/lib/libstripped.so.1 (x86_64), which is C++ with no local symbols" "M: a shared object with no .symtab"
want "$R/bin/stripfam (x86_64), which is C++ with no local symbols" "M: a program with no .symtab that NEEDs one of the archive's C++ images"
never "$R/bin/stripstdcxx" "a program with no .symtab that NEEDs only the distribution's libstdc++ and glibc passes (cctools' ld, measured 2026-12-25)"
never "$R/bin/stripos" "a program with no .symtab that NEEDs only the OS's libraries (glibc's sonames) passes"
never "$R/lib/libclean.so.1" "a C++ library with no copy passes"
echo "PASS: artifact-facts-elf-libcxx"
