#!/bin/sh
# platform: host-agnostic
# spec: scripts/elf-libcxx.sh "QUEUE 380" -- the ELF twin of macho-libcxx.sh, seeded from llvm-22's
#       build/check-images-linux.sh (d89b802): one line per C++ ELF image in macho-libcxx.sh's form, from the same
#       libcxx-own-exports.txt, so conformance's libcxx-boundary kinds judge Linux host archives too
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
E="$here/../scripts/elf-libcxx.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/elf-libcxx.XXXXXX")"; trap 'rm -rf "$w"' EXIT  # template: 10.9 BSD mktemp requires one
bad=0
fail() { echo "FAIL: $*"; bad=1; }
CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22")"
NM="$CL/bin/llvm-nm"; READOBJ="$CL/bin/llvm-readobj"; export NM READOBJ
# spec: scripts/elf-libcxx.sh "stand-in" -- stand-in libraries carry the sonames, so no Linux sysroot is needed
# spec: scripts/elf-libcxx.sh "no-symtab" -- every image a linker makes from real code keeps some local symbol; each
#       fixture gets one, so only a strip removes it
cc() { _a="$1"; shift; "$CL/bin/clang" --no-default-config "--target=$_a-unknown-linux-gnu" -fPIC -nostdlib -fuse-ld=lld \
  "--ld-path=$CL/bin/ld.lld" "$@" "$w/local.c"; }
cd "$w"
printf '__attribute__((used)) static int keep_local = 1;\n' > local.c
for s in libc++.so.1 libc++abi.so.1; do
  printf 'int stub_%s;\n' "$(echo "$s" | tr -c 'a-z0-9\n' _)" > s.c; cc x86_64 -shared "-Wl,-soname,$s" s.c -o "$s"
done
G='__attribute__((used, visibility("hidden"))) int guard __asm__("_ZGVZNSt3__116generic_categoryEvE6helper") = 0;'
API='void api(void) __asm__("_ZN1a1fENSt3__112basic_stringIcEE"); void api(void) {}'
USE='void use(void) __asm__("_ZNSt3__14coutE"); int f(void) { use(); return 0; }'
printf '%s\n%s\n' "$G" "$API" > guard.c
printf '%s\n' "$USE" > clean.c
printf 'int c(void) __asm__("_ZNSt3__16locale7classicEv");\nint c(void) { return 0; }\n' > own.c
printf '__attribute__((visibility("hidden"))) int t(void) __asm__("_ZNSt3__16vectorIiNS_9allocatorIiEEE9push_backEOi");\nint t(void) { return 0; }\nint f(void) { return t(); }\n' > tmpl.c
printf '__attribute__((visibility("hidden"))) int n __asm__("_ZSt7nothrow") = 0;\nint f(void) { return n; }\n' > nothrow.c
printf 'int f(void) { return 1; }\n' > plain.c
printf '%s\nvoid b(void) __asm__("_ZNSt3__117bad_function_callD1Ev"); void b(void) {}\n' "$API" > inline.c
printf '__attribute__((weak)) void w(void) __asm__("_ZN1a1gENSt3__112basic_stringIcEE"); void w(void) {}\n' > weak.c
printf 'extern __attribute__((weak)) void fin(void *) __asm__("__cxa_finalize");\nint at(void (*)(void *), void *, void *) __asm__("__cxa_atexit");\nstatic void d(void *p) { (void)p; }\nint f(void) { if (fin) fin(0); return at(d, 0, 0); }\n' > cimports.c
printf 'int __gxx_personality_v0(void);\nint f(void) { return __gxx_personality_v0(); }\n' > pers.c
printf 'V_1 { global: *; };\n' > v.map
printf 'extern __attribute__((weak)) int gc __asm__("_ZNSt3__116generic_categoryEv");\nint f(void) { return &gc != 0; }\n' > weakref.c
L="libc++.so.1 libc++abi.so.1"
# shellcheck disable=SC2086
{
cc x86_64 -shared -Wl,-soname,libguard.so.1 guard.c $L -o libguard.so.1
cc x86_64 -shared -Wl,-soname,libclean.so.1 clean.c $L -o libclean.so.1
cc x86_64 -shared -Wl,-soname,libown.so.1 own.c $L -o libown.so.1
cc x86_64 -shared -Wl,-soname,libtmpl.so.1 tmpl.c $L -o libtmpl.so.1
cc x86_64 -shared -Wl,-soname,libnothrow.so.1 nothrow.c $L -o libnothrow.so.1
cc x86_64 -shared -Wl,-soname,libguard.so.1 -Wl,--strip-all guard.c $L -o libstripped.so.1
cc x86_64 -shared -Wl,-soname,libplain.so.1 plain.c -o libplain.so.1
"$CL/bin/clang" --no-default-config --target=x86_64-unknown-linux-gnu -fPIC -nostdlib -fuse-ld=lld "--ld-path=$CL/bin/ld.lld" \
  -shared -Wl,-soname,libdynonly.so.1 clean.c $L -o libdynonly.so.1
cc x86_64 -shared -Wl,-soname,libcimports.so.1 -Wl,--strip-all cimports.c -o libcimports.so.1
cc x86_64 -shared -Wl,-soname,libpers.so.1 pers.c -o libpers.so.1
cc x86_64 -shared -Wl,-soname,libguard.so.1 guard.c $L -o libguardx.so.1
"$CL/bin/llvm-strip" -x libguardx.so.1
cc x86_64 -shared -Wl,-soname,libown.so.1 -Wl,--version-script,v.map -Wl,--strip-all own.c $L -o libownv.so.1
cc x86_64 -shared -Wl,-soname,libinline.so.1 inline.c $L -o libinline.so.1
cc x86_64 -shared -Wl,-soname,libweak.so.1 weak.c $L -o libweak.so.1
cc x86_64 -shared -Wl,-soname,libweakref.so.1 weakref.c $L -o libweakref.so.1
"$CL/bin/clang" --no-default-config --target=x86_64-unknown-linux-gnu -fPIC -c guard.c -o guard.o
cc aarch64 -shared -Wl,-soname,libarm.so.1 guard.c -o libarm.so.1
printf '%s\nvoid _start(void) {}\n' "$USE" > exe.c
cc x86_64 -Wl,-e,_start -Wl,--unresolved-symbols=ignore-all -Wl,--dynamic-linker=/lib64/ld-linux-x86-64.so.2 exe.c libguard.so.1 $L -o exe
}
want() {  # $1 = file, $2 = expected stdout (lines joined by |), $3 = why
  _rc=0; _o="$(sh "$E" "$1" 2>"$w/err" | tr '\n' '|')" || _rc=$?
  [ "$_rc" = 0 ] || { fail "$3: exit $_rc: $(cat "$w/err")"; return; }
  [ "$_o" = "$2" ] || fail "$3: want '$2', got '$_o'"
}
want libguard.so.1 "x86_64 image libguard.so.1 guard 1 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a copy of libc++ with its generic_category guard, exporting one std:: API"
want libown.so.1 "x86_64 image libown.so.1 guard 1 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a copy with no guard but one of libc++'s own exports (remill's locale::classic case)"
want libclean.so.1 "x86_64 image libclean.so.1 no-guard 0 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a clean C++ image that uses libcxx22's libc++"
# spec: scripts/elf-libcxx.sh "design limit" -- the blind spot macho-libcxx.sh shares: a copy that brought only
#       template instantiations defines nothing the list names, so it reads as no copy
want libtmpl.so.1 "x86_64 image libtmpl.so.1 no-guard 0 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a template-instantiation-only copy is not seen (the stated design limit)"
want libnothrow.so.1 "x86_64 image libnothrow.so.1 stateless 0 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "new.cpp's std::nothrow alone is stateless"
want libstripped.so.1 "x86_64 image libguard.so.1 no-guard 1 no-symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "with .symtab stripped the local guard cannot be read"
want libplain.so.1 "" "an image that is not C++ prints nothing"
want libdynonly.so.1 "x86_64 image libdynonly.so.1 no-guard 0 no-symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "the linker's own _DYNAMIC is no local symbol of the image's code"
want libcimports.so.1 "" "a C library's own __cxa_atexit and __cxa_finalize (crtbegin, atexit) do not make an image C++"
want libpers.so.1 "x86_64 image libpers.so.1 no-guard 0 symtab|" "__gxx_personality_v0 marks C++"
want libguardx.so.1 "x86_64 image libguard.so.1 no-guard 1 no-symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "strip -x keeps .symtab with its globals alone: the guard cannot be read (review of 33f467a9)"
want libownv.so.1 "x86_64 image libown.so.1 guard 1 no-symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a versioned .dynsym export (name@@V_1) is read less its version"
want libinline.so.1 "x86_64 image libinline.so.1 no-guard 2 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a name libc++ headers define inline (libcxx-own-exports-inline.txt) is no sign of a copy"
want libweak.so.1 "x86_64 image libweak.so.1 no-guard 0 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a weak std:: export (a template instantiation, typeinfo) is no API"
want libweakref.so.1 "x86_64 image libweakref.so.1 no-guard 0 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a weak undefined reference to generic_category defines nothing"
want libarm.so.1 "arm64 image libarm.so.1 guard 1 symtab|" "an aarch64 image is arm64, as conformance names it"
want exe "x86_64 image - no-guard 0 symtab|x86_64 loads libguard.so.1|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" \
  "a program has no soname"
want libc++.so.1 "" "a stand-in with no C++ symbol and no libc++ NEEDED is not C++"
# spec: scripts/elf-libcxx.sh "QUEUE 380" -- a job with no clang22 (no reader given or found) reads with shipyard's own, fetched
_o="$(env -u NM -u READOBJ PATH=/usr/bin:/bin SHIPYARD_MG_PREFIX="$w/none" sh "$E" libguard.so.1 2>"$w/err" | tr '\n' '|')" || :
[ "$_o" = "x86_64 image libguard.so.1 guard 1 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" ] \
  || fail "with no reader given or found, shipyard's clang22 is fetched to read it: got '$_o': $(cat "$w/err")"
# spec: scripts/elf-libcxx.sh "QUEUE 380" -- clang-22's collect: NM an llvm-nm alone in a directory, READOBJ unset, no installed
#       clang22: the readobj alone is fetched, and the given NM kept
mkdir -p "$w/nmonly"; ln -s "$NM" "$w/nmonly/llvm-nm"
_o="$(env -u READOBJ NM="$w/nmonly/llvm-nm" PATH=/usr/bin:/bin SHIPYARD_MG_PREFIX="$w/none" sh "$E" libguard.so.1 2>"$w/err" | tr '\n' '|')" || :
[ "$_o" = "x86_64 image libguard.so.1 guard 1 symtab|x86_64 loads libc++.so.1|x86_64 loads libc++abi.so.1|" ] \
  || fail "a given NM with no llvm-readobj beside it fetches only READOBJ: got '$_o': $(cat "$w/err")"
_rc=0; env -u READOBJ NM="$w/nonesuch" PATH=/usr/bin:/bin SHIPYARD_MG_PREFIX="$w/none" sh "$E" libguard.so.1 >/dev/null 2>&1 || _rc=$?
[ "$_rc" = 4 ] || fail "a given NM that is missing is never replaced: exit 4, got $_rc"
_rc=0; sh "$E" guard.o >/dev/null 2>&1 || _rc=$?; [ "$_rc" = 1 ] || fail "a relocatable object is not an image: exit 1, got $_rc"
printf 'not elf\n' > text
_rc=0; sh "$E" text >/dev/null 2>&1 || _rc=$?; [ "$_rc" = 1 ] || fail "a file that is not ELF exits 1, got $_rc"
"$CL/bin/llvm-ar" rc lib.a guard.c 2>/dev/null || :
_rc=0; sh "$E" lib.a >/dev/null 2>&1 || _rc=$?; [ "$_rc" = 1 ] || fail "a static archive is not an image: exit 1, got $_rc"
_rc=0; NM="$w/nonesuch" sh "$E" libguard.so.1 >/dev/null 2>&1 || _rc=$?; [ "$_rc" = 4 ] || fail "a missing reader exits 4, got $_rc"
_rc=0; sh "$E" >/dev/null 2>&1 || _rc=$?; [ "$_rc" = 2 ] || fail "no FILE is a usage error, got $_rc"
[ "$bad" = 0 ] || exit 1
echo "PASS: elf-libcxx"
