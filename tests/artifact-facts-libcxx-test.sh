#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "One libc++ per C++-ABI boundary" (QUEUE 357) --
#       artifact-facts.sh emits libcxx-image and libcxx-load facts for every C++ slice, and conformance's
#       libcxx-boundary check fails two images that each carry their own copy of libc++ where one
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
buildxx() { "$CL/bin/clang++" --no-default-config -Wno-unused-command-line-argument -fuse-ld=lld --ld-path="$CL/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$S9" -nostdinc++ -isystem "$CL/include/c++/v1" "$@" -nostdlib++ "$CL/lib/libc++.a" -lc++abi -Wl,-U,_aligned_alloc; }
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
L='__attribute__((used)) static long local;'
printf '%s\n%s\n' "$L" "$STD" > libng.c
build -dynamiclib -install_name @rpath/libng.dylib libng.c -o src/lib/libng.dylib
printf '%s\nvoid _ZN1a1fENSt3__112basic_stringIcEE(void);\nint main(void) { _ZN1a1fENSt3__112basic_stringIcEE(); return 0; }\n' "$G" > guardlinks.c
build guardlinks.c src/lib/libng.dylib -o src/bin/guardlinks
build usesa.c -Wl,-weak_library,src/lib/liba.dylib -o src/bin/weaka
printf '%s\nvoid r(void) {}\n' "$G" > libre.c
build -dynamiclib -install_name @rpath/libgr.dylib libb.c -o src/lib/libgr.dylib
build -dynamiclib -install_name @rpath/libre.dylib libre.c -Wl,-reexport_library,src/lib/libgr.dylib -o src/lib/libre.dylib
build -dynamiclib -install_name @rpath/libelse.dylib oslib.c -o stubs/libelse.dylib
build -dynamiclib -install_name /System/Library/Frameworks/Fake.framework/Fake oslib.c -o stubs/fake.dylib
build -Wl,-x strippedos.c stubs/libelse.dylib -o src/bin/strippedrp
build -Wl,-x strippedos.c stubs/fake.dylib -o src/bin/strippedsys
printf '%s\nvoid _ZNKSt3__16locale4nameEv(void) {}\n' "$G" > libk.c
build -dynamiclib -install_name @rpath/libk.dylib libk.c -o src/lib/libk.dylib
printf '%s\nvoid _ZNSt3__116generic_categoryEv(void) {}\n%s\n' "$L" "$STD" > libold.c
build -dynamiclib -install_name @rpath/libold.dylib libold.c -o src/lib/libold.dylib
printf '__attribute__((used)) static long _ZGVZNSt3__116generic_categoryEvE8instance;\n%s\n' "$STD" > libgv.c
build -dynamiclib -install_name @rpath/libgv.dylib libgv.c -o src/lib/libgv.dylib
mkdir -p src/lib/one src/lib/two
printf '%s\nvoid d(void) {}\n' "$G" > libdup.c
build -dynamiclib -install_name @rpath/one/libdup.dylib libdup.c -o src/lib/one/libdup.dylib
build -dynamiclib -install_name @rpath/two/libdup.dylib libdup.c -o src/lib/two/libdup.dylib
printf '%s\n' "$STD" > libdupstub.c
build -dynamiclib -install_name @rpath/libdup.dylib libdupstub.c -o stubs/libdup.dylib
build usesa.c stubs/libdup.dylib -o src/bin/dupuser
build shared.c stubs/libdup.dylib -o src/bin/dupother
printf '%s\n%s\n' "$L" "$STD" > libdupq.c
build -dynamiclib -install_name @rpath/one/libdupq.dylib libdupq.c -o src/lib/one/libdupq.dylib
build -dynamiclib -install_name @rpath/two/libdupq.dylib libdupq.c -o src/lib/two/libdupq.dylib
build -dynamiclib -install_name @rpath/libdupq.dylib libdupq.c -o stubs/libdupq.dylib
build -Wl,-x strippeda.c stubs/libdupq.dylib -o src/bin/dupquiet
build usesa.c stubs/libdupq.dylib -o src/bin/dupone
build -dynamiclib -install_name /usr/lib/../local/lib/libnorm.dylib oslib.c -o stubs/libnorm.dylib
build -Wl,-x strippedos.c stubs/libnorm.dylib -o src/bin/strippednorm
printf '#include <string>\nnamespace foo { struct W { std::string name(); }; }\nstd::string foo::W::name() { return std::string("w") + std::to_string(42); }\n' > repro.cpp
buildxx -dynamiclib -install_name @rpath/librepro.dylib repro.cpp -o src/lib/librepro.dylib
printf '#include <string>\nextern "C" const char *capi_name(void) { static std::string s = std::to_string(7); return s.c_str(); }\n' > capi.cpp
buildxx -dynamiclib -install_name @rpath/libcapi.dylib capi.cpp -o src/lib/libcapi.dylib
printf '%s\nvoid _ZNKSt3__115basic_stringbufIcNS_11char_traitsIcEENS_9allocatorIcEEE3strEv(void) {}\n' "$L" > libtmpl.c
build -dynamiclib -install_name @rpath/libtmpl.dylib libtmpl.c -o src/lib/libtmpl.dylib
printf '%s\n%s\nvoid _ZNSt3__117bad_function_callD1Ev(void) {}\n' "$L" "$STD" > libbfc.c
build -dynamiclib -install_name @rpath/libbfc.dylib libbfc.c -o src/lib/libbfc.dylib
printf '%s\nvoid _ZSt17__throw_bad_allocv(void) {}\nvoid _ZNSt3__14coutE(void);\nvoid nw(void) { _ZNSt3__14coutE(); }\n' "$L" > libnew.c
build -dynamiclib -install_name @rpath/libnew.dylib libnew.c stubs/oslibcxx.dylib -o src/lib/libnew.dylib
printf '%s\nconst int _ZSt7nothrow = 0;\nvoid nw(void);\nvoid _ZNSt3__14coutE(void);\nint main(void) { nw(); _ZNSt3__14coutE(); return 0; }\n' "$L" > newuser.c
build newuser.c src/lib/libnew.dylib stubs/oslibcxx.dylib -o src/bin/newuser
mkdir -p src/lib/a src/lib/b src/lib/c src/lib/d
printf '%s\n%s\n' "$L" "$STD" > noguard.c
printf '%s\nvoid d(void) {}\n' "$G" > guarded.c
build -dynamiclib -install_name @rpath/libd.dylib noguard.c -o src/lib/a/libd.dylib
build -dynamiclib -install_name @rpath/libd.dylib guarded.c -o src/lib/b/libd.dylib
build -dynamiclib -install_name @rpath/libe.dylib guarded.c -o src/lib/c/libe.dylib
build -dynamiclib -install_name @rpath/libe.dylib noguard.c -o src/lib/d/libe.dylib
build -dynamiclib -install_name @rpath/libd.dylib libdupstub.c -o stubs/libd.dylib
build -dynamiclib -install_name @rpath/libe.dylib libdupstub.c -o stubs/libe.dylib
build usesa.c stubs/libd.dylib -o src/bin/sameid1
build usesa.c stubs/libe.dylib -o src/bin/sameid2
build -dynamiclib -install_name @rpath/libq.dylib guarded.c -o src/lib/libq.dylib
build -dynamiclib -install_name //lib/libq.dylib libdupstub.c -o stubs/libq-slash.dylib
build -dynamiclib -install_name /bin/../lib/libq.dylib libdupstub.c -o stubs/libq-dotdot.dylib
build -dynamiclib -install_name @loader_path/../../lib/libq.dylib libdupstub.c -o stubs/libq-pastroot.dylib
build usesa.c stubs/libq-slash.dylib -o src/bin/absq1
build usesa.c stubs/libq-dotdot.dylib -o src/bin/absq2
build usesa.c stubs/libq-pastroot.dylib -o src/bin/pastroot
build -dynamiclib -install_name /../lib/libq.dylib libdupstub.c -o stubs/libq-rootdotdot.dylib
build usesa.c stubs/libq-rootdotdot.dylib -o src/bin/absq3
mkdir -p src/opt/lib src/x
build -dynamiclib -install_name @rpath/libp.dylib guarded.c -o src/opt/lib/libp.dylib
build -dynamiclib -install_name /opt/lib/libp.dylib noguard.c -o src/x/libz.dylib
build -dynamiclib -install_name /opt/lib/libp.dylib libdupstub.c -o stubs/libp.dylib
build usesa.c stubs/libp.dylib -o src/bin/pathwins
build -dynamiclib -install_name @rpath/libr.dylib guarded.c -o src/lib/libr.dylib
build -dynamiclib -install_name @loader_path/../lib/libr.dylib noguard.c -o src/x/libry.dylib
build -dynamiclib -install_name @loader_path/../lib/libr.dylib libdupstub.c -o stubs/libr.dylib
build usesa.c stubs/libr.dylib -o src/bin/lpwins
printf 'int main(void) { return 0; }\n' > c.c
build c.c -o src/bin/c
# spec: scripts/macho-libcxx.sh "no-hidden-code" (QUEUE 369) -- a stripped slice whose every function start is an export
#       and whose every section of code starts at one carries no libc++ code, so it is at most stateless; anything
#       short of that proof stays no-symtab
printf 'void _ZNSt3__14coutE(void);\nvoid nh(void) { _ZNSt3__14coutE(); }\n' > nohid.c
build -O2 -dynamiclib -install_name @rpath/libnohid.dylib -Wl,-x nohid.c src/lib/libc++.1.dylib -o src/lib/libnohid.dylib
build -O2 -dynamiclib -install_name @rpath/libnohidos.dylib -Wl,-x nohid.c stubs/oslibcxx.dylib -o src/lib/libnohidos.dylib
build -O2 -dynamiclib -install_name @rpath/libnofs.dylib -Wl,-x -Wl,-no_function_starts nohid.c stubs/oslibcxx.dylib -o src/lib/libnofs.dylib
printf 'const int nf = 1;\n' > nofn.c
build -O2 -dynamiclib -install_name @rpath/libnofn.dylib -Wl,-x nofn.c stubs/oslibcxx.dylib -o src/lib/libnofn.dylib
printf '\t.text\n\tmovl $5, %%eax\n\tretq\n\t.globl _api\n_api:\tmovl $1, %%eax\n\tretq\n' > ahead.s
build -dynamiclib -install_name @rpath/libahead.dylib -Wl,-x ahead.s stubs/oslibcxx.dylib -o src/lib/libahead.dylib
buildxx -O2 -dynamiclib -install_name @rpath/libhidcopy.dylib -Wl,-exported_symbol,_capi_name -Wl,-x -Wl,-dead_strip capi.cpp -o src/lib/libhidcopy.dylib
printf 'void _ZNSt3__14coutE(void);\nstatic __attribute__((noinline)) int h(int x) { _ZNSt3__14coutE(); return x * 3; }\nint api(int x) { return h(x) + 1; }\n' > locsym.c
build -O2 -dynamiclib -install_name @rpath/liblocsym.dylib locsym.c stubs/oslibcxx.dylib -o src/lib/liblocsym.dylib
# spec: scripts/macho-libcxx.sh "no-hidden-code" -- a start counts only at a defined external: here the helper keeps its local
#       symbol and LC_DYSYMTAB is made to count none, so only the symbol's own type says it is not exported
python3 - src/lib/liblocsym.dylib <<'PY2'
import struct, sys
b = bytearray(open(sys.argv[1], 'rb').read())
ncmds = struct.unpack_from('<I', b, 16)[0]; o = 32
for _ in range(ncmds):
    cmd, size = struct.unpack_from('<II', b, o)
    if cmd == 0xb: struct.pack_into('<I', b, o + 12, 0)
    o += size
open(sys.argv[1], 'wb').write(b)
PY2
# spec: scripts/check-artifact-conformance.sh "no-hidden-code" -- B and R need a copy read, so a std:: API no hidden
#       start was found behind, loading a name two images with copies share, gets neither
printf 'void _ZNSt3__14coutE(void);\nvoid _ZN1a1fENSt3__112basic_stringIcEE(void) { _ZNSt3__14coutE(); }\n' > nhapi.c
build -O2 -dynamiclib -install_name @rpath/libnhapi.dylib -Wl,-x nhapi.c stubs/oslibcxx.dylib stubs/libdup.dylib -o src/lib/libnhapi.dylib
# spec: scripts/macho-libcxx.sh "no-hidden-code" -- a hidden function in a code section of its own has a start too
printf 'void _ZNSt3__14coutE(void);\n__attribute__((noinline, section("__TEXT,__mytext,regular,pure_instructions"))) static int hs(int x) { _ZNSt3__14coutE(); return x * 3; }\nint api(int x) { return hs(x) + 1; }\n' > sect.c
build -O2 -dynamiclib -install_name @rpath/libsect.dylib -Wl,-x sect.c stubs/oslibcxx.dylib -o src/lib/libsect.dylib
# spec: scripts/macho-libcxx.sh "no-hidden-code" -- only a symbol defined in a section marks a function: an absolute
#       external at a hidden function's start is none, so this is built twice, the second time with it at that address
mkabs() { printf '\t.text\n\t.globl _api\n_api:\tcallq _hid\n\tretq\n_hid:\tmovl $3, %%eax\n\tretq\n\t.globl _abs\n_abs = %s\n' "$1" > abs.s
  build -dynamiclib -install_name @rpath/libabs.dylib -Wl,-x abs.s stubs/oslibcxx.dylib -o src/lib/libabs.dylib; }
mkabs 0
hid="$("$CL/bin/llvm-objdump" --macho --function-starts src/lib/libabs.dylib | awk 'NR > 1 && /^[0-9a-f]+$/ { a = $1 } END { print a }')"
mkabs "0x$hid"
"$NM" -m src/lib/libabs.dylib | grep -q "^0*$(printf '%s' "$hid" | sed 's/^0*//') (absolute) external _abs$" \
  || fail "the absolute symbol sits at the hidden function's start: $("$NM" -m src/lib/libabs.dylib)"

( cd src && tar -czf "$w/dist/t-1.0.0-mavericks.1.tgz" bin lib opt x ) || exit 1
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
has "libcxx-image $T bin/strippeda x86_64 EXECUTE - stateless 0 no-hidden-code" "a C++ program with no local symbols whose one function is its exported main"
has "libcxx-image $T lib/libnohid.dylib x86_64 DYLIB @rpath/libnohid.dylib stateless 0 no-hidden-code" "S1: every function start is an export, so no hidden code, and at most stateless"
has "libcxx-image $T lib/libnohidos.dylib x86_64 DYLIB @rpath/libnohidos.dylib stateless 0 no-hidden-code" "S1 on the OS's libc++ too"
has "libcxx-image $T lib/libnofs.dylib x86_64 DYLIB @rpath/libnofs.dylib no-guard 0 no-symtab" "S1: no LC_FUNCTION_STARTS proves nothing"
has "libcxx-image $T lib/libnofn.dylib x86_64 DYLIB @rpath/libnofn.dylib no-guard 0 no-symtab" "S1: an LC_FUNCTION_STARTS with no entry proves nothing"
has "libcxx-image $T lib/libahead.dylib x86_64 DYLIB @rpath/libahead.dylib no-guard 0 no-symtab" "S1: code ahead of a section's first function start is unaccounted for"
has "libcxx-image $T lib/libhidcopy.dylib x86_64 DYLIB @rpath/libhidcopy.dylib no-guard 0 no-symtab" "S1: a hidden static libc++ brings function starts that are no export"
has "libcxx-image $T lib/liblocsym.dylib x86_64 DYLIB @rpath/liblocsym.dylib no-guard 0 no-symtab" "S1: a start at a symbol that is not external is hidden code"
has "libcxx-image $T lib/libnhapi.dylib x86_64 DYLIB @rpath/libnhapi.dylib stateless 1 no-hidden-code" "S1: a std:: API with no hidden start is still a possible copy"
has "libcxx-image $T lib/libsect.dylib x86_64 DYLIB @rpath/libsect.dylib no-guard 0 no-symtab" "S1: a hidden function in a code section of its own has a start that is no export"
has "libcxx-image $T lib/libabs.dylib x86_64 DYLIB @rpath/libabs.dylib no-guard 0 no-symtab" "S1: only a symbol defined in a section marks a function, never an absolute one at its address"
has "libcxx-image $T lib/libng.dylib x86_64 DYLIB @rpath/libng.dylib no-guard 1 symtab" "a std:: API with no libc++ inside"
has "libcxx-load $T bin/weaka x86_64 @rpath/liba.dylib" "a weak load is a load"
has "libcxx-load $T lib/libre.dylib x86_64 @rpath/libgr.dylib" "a re-export is a load"
has "libcxx-image $T lib/libk.dylib x86_64 DYLIB @rpath/libk.dylib guard 1 symtab" "a const member (NKSt3__1) is a std:: export"
has "libcxx-image $T lib/libold.dylib x86_64 DYLIB @rpath/libold.dylib guard 2 symtab" "a defined std::generic_category() marks a libc++, guard or not"
has "libcxx-image $T lib/libgv.dylib x86_64 DYLIB @rpath/libgv.dylib guard 1 symtab" "any generic_category guard marks a libc++, whatever its helper's name"
has "libcxx-image $T lib/libbfc.dylib x86_64 DYLIB @rpath/libbfc.dylib no-guard 2 symtab" "a name libc++ headers define inline for back-deployment is no sign of a copy"
has "libcxx-image $T lib/libtmpl.dylib x86_64 DYLIB @rpath/libtmpl.dylib no-guard 1 symtab" "limit: a copy that defines only template instantiations is not seen"
has "libcxx-image $T lib/libnew.dylib x86_64 DYLIB @rpath/libnew.dylib stateless 0 symtab" "a copy of new.cpp's stateless pieces alone"
has "libcxx-image $T bin/newuser x86_64 EXECUTE - stateless 0 symtab" "std::nothrow alone is the stateless kind too"
lacks "^libcxx-image $T bin/c " "a C program is not a C++ image"
lacks "^libcxx-load $T lib/liba.dylib .*liba.dylib" "a dylib's own install name is not a load"
has end-of-facts "a run that read every Mach-O ends its stream"

out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" && fail "a release carrying these fails conformance: $out"
want() { printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -qF "$1" || fail "$2 -- want '$1' in: $(printf '%s\n' "$out" | grep libcxx-boundary)"; }
never() { printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -qF "$1" && fail "$2 -- got: $(printf '%s\n' "$out" | grep libcxx-boundary | grep -F "$1")"; return 0; }
want "bin/usesa (x86_64) and lib/liba.dylib each carry their own copy of libc++" "A: two images with their own libc++, one linking the other"
want "lib/liba.dylib (x86_64), which exports 1 std:: symbol" "B: a dylib carrying its own libc++ under a std:: API"
never "lib/libc++.1.dylib (x86_64), which exports" "B: a libc++ is the one image that may"
never "lib/libb.dylib" "a guard with no std:: API that nothing links passes"
never "lib/libw.dylib" "a library whose only std:: exports are weak passes (paseo's node-pty pty.node, 2026-12-23)"
never "bin/solo" "a program with its own libc++ that links nothing passes"
never "bin/shared" "a program that binds its std:: symbols from the dylib passes"
never "bin/guardlinks" "a program with its own libc++ that links a C++ dylib with none passes"
want "bin/weaka (x86_64) and lib/liba.dylib each carry their own copy of libc++" "A: a weak load links as surely as a strong one"
want "lib/libre.dylib (x86_64) and lib/libgr.dylib each carry their own copy of libc++" "A: a re-export links"
want "lib/libk.dylib (x86_64), which exports 1 std:: symbol" "B: a const member is a std:: API"
want "lib/libold.dylib (x86_64), which exports 2 std:: symbols" "B: a libc++ with no guard variable still carries one"
want "lib/libgv.dylib (x86_64), which exports 1 std:: symbol" "B: a guard under another helper's name"
want "bin/strippedrp (x86_64), which is C++ with no local symbols" "cannot-measure: an unresolved load that is not the OS's counts as a boundary"
never "bin/strippedsys" "a /System/ load is the OS's"
want "bin/dupuser (x86_64), which loads @rpath/libdup.dylib, and more than one of its images has that name" "cannot-measure: a load whose basename two images share cannot be resolved"
never "bin/dupone" "no R when only the loader carries a copy: A needs one on both sides"
never "bin/dupother" "no R when only the candidates carry one"
never "bin/dupquiet (x86_64), which loads" "no R where no image on either side carries a copy: no resolution could make an A (swift's toolchain pkg, 2026-12-23)"
want "bin/dupquiet (x86_64), which is C++ with no local symbols" "an ambiguous load still counts as a boundary for cannot-measure"
want "bin/strippednorm (x86_64), which is C++ with no local symbols" "a load path is normalized before it is taken for the OS's: /usr/lib/../local is not"
want "lib/librepro.dylib (x86_64), which exports" "B: a static libc++ that never pulled system_error.cpp is still a copy (review of b3339583)"
want "lib/libcapi.dylib (x86_64), which exports" "B: a C API over a static libc++ exports libc++'s own std:: symbols"
never "lib/libbfc.dylib" "a back-deploy inline name is no copy"
never "lib/libtmpl.dylib" "limit, tested: a copy of template instantiations alone passes"
want "bin/newuser (x86_64) and lib/libnew.dylib each carry their own copy of libc++ (only new.cpp's stateless" "A: two stateless copies still fail, and say so"
want "bin/sameid1 (x86_64), which loads @rpath/libd.dylib, and more than one of its images has that name" "two images with one install name are ambiguous, never the first listed (review of 71de8d94)"
want "bin/sameid2 (x86_64), which loads @rpath/libe.dylib, and more than one of its images has that name" "the same, the guarded copy listed first"
want "bin/absq1 (x86_64) and lib/libq.dylib each carry" "A: an absolute load with // still resolves"
want "bin/absq2 (x86_64) and lib/libq.dylib each carry" "A: an absolute load with .. still resolves"
want "bin/pastroot (x86_64) and lib/libq.dylib each carry" "A: a .. past the root stays at the root, as the kernel does (a pkg installs at /)"
want "bin/absq3 (x86_64) and lib/libq.dylib each carry" "A: an absolute /../ stays at the root too"
want "bin/lpwins (x86_64) and lib/libr.dylib each carry" "A: an @loader_path load is opened by path too, so the file there wins the same way"
want "bin/pathwins (x86_64) and opt/lib/libp.dylib each carry" "A: dyld opens an absolute load by path, so the file at that path wins over an image whose install name is that path"
never "bin/plaincxx" "a program on the shared libc++ passes"
want "lib/libstripped.dylib (x86_64), which is C++ with no local symbols" "cannot-measure: a stripped C++ dylib fails"
want "bin/strippeda (x86_64) and lib/liba.dylib may each carry a copy of libc++" "A: a stripped program with no hidden code that loads a C++ dylib it ships with a copy fails, as at most stateless"
never "bin/strippeda (x86_64), which is C++ with no local symbols" "the A names it once"
want "lib/libnohid.dylib (x86_64) and lib/libc++.1.dylib may each carry a copy of libc++" "A: S1 narrows to stateless, never to a pass"
want "lib/libnohidos.dylib (x86_64), which is C++ with no local symbols, and no hidden function start was found in it" "S: a dylib S1 clears still fails where cannot-measure did"
want "lib/libnhapi.dylib (x86_64), which is C++ with no local symbols, and no hidden function start was found in it" "S: a std:: API with no hidden start fails as S"
never "lib/libnhapi.dylib (x86_64), which exports" "B needs a copy read, never a possible one, so no B: line is ever written for one"
never "lib/libnhapi.dylib (x86_64), which loads" "R needs a copy read on the loader's side"
for _m in libnofs libnofn libahead libhidcopy liblocsym libsect libabs; do
  want "lib/$_m.dylib (x86_64), which is C++ with no local symbols, so" "cannot-measure: $_m proves nothing"
done
printf '%s\n' "$out" | grep -F 'may each carry a copy of libc++' | grep -qF "only new.cpp's stateless" && fail "an A beside a slice S1 cleared is never the A-stateless kind, which may be grandfathered"
never "bin/strippedos" "an executable that links only OS libraries has no boundary, stripped or not"
want "bin/strippedfam (x86_64), which is C++ with no local symbols" "cannot-measure: a stripped C++ program that links another family product's library fails"
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: checked 64 C++ slices' || fail "the check says how many C++ slices it read: $out"

printf '# t\n\n## Conformance deviations\n- libcxx-boundary:lib/liba.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:bin/usesa: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libstripped.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:bin/strippeda: fixture; exit: keep local symbols\n- libcxx-boundary:bin/strippedfam: fixture; exit: keep local symbols\n- libcxx-boundary:bin/weaka: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libre.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libk.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libold.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libgv.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:bin/strippedrp: fixture; exit: keep local symbols\n- libcxx-boundary:bin/dupuser: fixture; exit: distinct install names\n- libcxx-boundary:bin/dupquiet: fixture; exit: keep local symbols\n- libcxx-boundary:bin/newuser: fixture; exit: link libcxx22\n- libcxx-boundary:bin/sameid1: fixture; exit: distinct install names\n- libcxx-boundary:bin/sameid2: fixture; exit: distinct install names\n- libcxx-boundary:bin/absq1: fixture; exit: link libcxx22\n- libcxx-boundary:bin/absq2: fixture; exit: link libcxx22\n- libcxx-boundary:bin/absq3: fixture; exit: link libcxx22\n- libcxx-boundary:bin/pastroot: fixture; exit: link libcxx22\n- libcxx-boundary:bin/pathwins: fixture; exit: link libcxx22\n- libcxx-boundary:bin/lpwins: fixture; exit: link libcxx22\n- libcxx-boundary:bin/strippednorm: fixture; exit: keep local symbols\n- libcxx-boundary:lib/librepro.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libcapi.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libnohid.dylib: fixture; exit: link libcxx22\n- libcxx-boundary:lib/libnohidos.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/libnofs.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/libnofn.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/libahead.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/libhidcopy.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/liblocsym.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/libnhapi.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/libsect.dylib: fixture; exit: keep local symbols\n- libcxx-boundary:lib/libabs.dylib: fixture; exit: keep local symbols\n' > "$w/INGREDIENTS.md"
facts="$(MAVERGREEN_RELEASES="file://$w/no-releases" MAVERGREEN_PKG_CACHE="$w/no-cache" sh "$AF" "$w/dist" 1.0.0-mavericks.1 "$w" 2>"$w/err")" \
  || fail "artifact-facts failed: $(cat "$w/err")"
out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep '^conformance: libcxx-boundary: ' | grep -v -e ': checked ' -e ': DECLARED DEVIATION ' && fail "declared paths pass: $out"
GF='libcxx-image t.pkg usr/local/mavergreen/clang22/lib/libclang-cpp.dylib x86_64 DYLIB @rpath/libclang-cpp.dylib guard 1965 symtab'
base="$(printf '%s\n' "$facts" | grep -v -e '^libcxx-' -e '^end-of-facts$')"
out="$(printf '%s\nrepository Mavergreen/clang-22\n%s\nend-of-facts\n' "$base" "$GF" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^::warning::conformance: libcxx-boundary: .*libclang-cpp.dylib.*(grandfathered: libcxx-boundary clang-22 B:usr/local/mavergreen/clang22/lib/libclang-cpp.dylib)' \
  || fail "clang22's libclang-cpp.dylib is grandfathered for clang-22 and warns: $out"
out="$(printf '%s\nrepository Mavergreen/other\n%s\nend-of-facts\n' "$base" "$GF" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libclang-cpp.dylib' || fail "the grandfather line is clang-22's alone: $out"
GM='libcxx-image t.pkg usr/local/mavergreen/clang22/lib/libclang-cpp.dylib x86_64 DYLIB @rpath/libclang-cpp.dylib no-guard 0 no-symtab'
out="$(printf '%s\nrepository Mavergreen/clang-22\n%s\nend-of-facts\n' "$base" "$GM" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libclang-cpp.dylib (x86_64), which is C++ with no local symbols' \
  || fail "the grandfather line excuses the std:: API alone, never cannot-measure: $out"
GA="$GF
libcxx-load t.pkg usr/local/mavergreen/clang22/lib/libclang-cpp.dylib x86_64 @rpath/libLLVM.dylib
libcxx-image t.pkg usr/local/mavergreen/clang22/lib/libLLVM.dylib x86_64 DYLIB @rpath/libLLVM.dylib guard 0 symtab"
out="$(printf '%s\nrepository Mavergreen/clang-22\n%s\nend-of-facts\n' "$base" "$GA" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libclang-cpp.dylib (x86_64) and usr/local/mavergreen/clang22/lib/libLLVM.dylib each carry their own copy of libc++' \
  || fail "the grandfather line excuses the std:: API alone, never two copies linked together: $out"
printf '%s\n' "$out" | grep -q '^::warning::conformance: libcxx-boundary: .*libclang-cpp.dylib (x86_64), which exports' \
  || fail "beside an A, the grandfathered std:: API still only warns: $out"

cp -R "$here/../scripts" "$w/noscripts"; rm "$w/noscripts/libcxx-own-exports.txt"
rc=0; sh "$w/noscripts/macho-libcxx.sh" "$w/src/lib/liba.dylib" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 4 ] || fail "macho-libcxx.sh with no marker list exits 4, never reads every image as copy-free: got $rc"

JI='libcxx-image t.pkg usr/local/mavergreen/jdk25/lib/libjimage.dylib x86_64 DYLIB @rpath/libjimage.dylib stateless 0 symtab
libcxx-load t.pkg usr/local/mavergreen/jdk25/lib/libjimage.dylib x86_64 @rpath/libjvm.dylib'
JV='libcxx-image t.pkg usr/local/mavergreen/jdk25/lib/server/libjvm.dylib x86_64 DYLIB @rpath/libjvm.dylib stateless 0 symtab'
out="$(printf '%s\nrepository Mavergreen/jdk-25\n%s\n%s\nend-of-facts\n' "$base" "$JI" "$JV" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^::warning::conformance: libcxx-boundary: .*libjimage.dylib (x86_64) and .*libjvm.dylib each carry .*(grandfathered: libcxx-boundary jdk-25 A-stateless:usr/local/mavergreen/jdk25/lib/libjimage.dylib)' \
  || fail "jdk-25's A between two stateless copies is grandfathered and warns: $out"
out="$(printf '%s\nrepository Mavergreen/jdk-25\n%s\n%s\nend-of-facts\n' "$base" "$JI" "$(printf '%s' "$JV" | sed 's/ stateless / guard /')" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libjimage.dylib (x86_64) and .*libjvm.dylib each carry their own copy of libc++, and' \
  || fail "the grandfather line re-fires once libjvm carries any other marker: $out"
out="$(printf '%s\nrepository Mavergreen/jdk-25\n%s\n%s\nend-of-facts\n' "$base" "$(printf '%s' "$JI" | sed 's/ stateless / guard /')" "$JV" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libjimage.dylib (x86_64) and .*libjvm.dylib each carry their own copy of libc++, and' \
  || fail "the grandfather line re-fires once libjimage carries any other marker: $out"

out="$(printf '%s\nrepository Mavergreen/jdk-25\n%s\n%s\nend-of-facts\n' "$base" "$(printf '%s' "$JI" | sed 's/ stateless 0 / stateless 3 /')" "$JV" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libjimage.dylib (x86_64), which exports 3 std:: symbols' \
  || fail "jdk-25's A-stateless line never excuses a B on the same path: $out"
CS='libcxx-image t.pkg usr/local/mavergreen/clang22/lib/libclang-cpp.dylib x86_64 DYLIB @rpath/libclang-cpp.dylib stateless 0 symtab
libcxx-load t.pkg usr/local/mavergreen/clang22/lib/libclang-cpp.dylib x86_64 @rpath/libLLVM.dylib
libcxx-image t.pkg usr/local/mavergreen/clang22/lib/libLLVM.dylib x86_64 DYLIB @rpath/libLLVM.dylib stateless 0 symtab'
out="$(printf '%s\nrepository Mavergreen/clang-22\n%s\nend-of-facts\n' "$base" "$CS" | sh "$S" 2>&1)" || :
printf '%s\n' "$out" | grep -q '^conformance: libcxx-boundary: .*libclang-cpp.dylib (x86_64) and .*libLLVM.dylib each carry' \
  || fail "clang-22's B line never excuses a stateless A on the same path: $out"

echo "PASS: artifact-facts-libcxx"
