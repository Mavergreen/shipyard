#!/bin/sh
# platform: host-agnostic
set -eu
unset GITHUB_REPOSITORY
here="$(cd "$(dirname "$0")" && pwd)"
AF="$here/../scripts/artifact-facts.sh"
S="$here/../scripts/check-artifact-conformance.sh"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/af-cxxabi.XXXXXX")" && pwd)"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $*"; exit 1; }

S9="$(sh "$here/../scripts/fetch_sdk.sh")"
CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22")"
LIPO="$CL/bin/llvm-lipo"; OTOOL="$CL/bin/llvm-otool"; NM="$CL/bin/llvm-nm"; AR="$CL/bin/llvm-ar"
export LIPO OTOOL NM
mkdir -p "$w/src/bin" "$w/src/lib" "$w/stubs" "$w/dist"
cd "$w"
build() { "$CL/bin/clang" --no-default-config -Wno-unused-command-line-argument -fuse-ld=lld --ld-path="$CL/bin/ld64.lld" -target x86_64-apple-macos10.9 -isysroot "$S9" "$@"; }

printf 'void __cxa_throw(void) {}\nint main(void) { return 0; }\n' > throws.c
printf 'void __cxa_call_terminate(void) {}\nvoid __cxa_init_primary_exception(void) {}\nvoid __cxa_throw_bad_array_new_length(void) {}\nvoid __cxa_uncaught_exceptions(void) {}\nint main(void) { return 0; }\n' > backfills.c
printf 'void *_ZTVN10__cxxabiv119__pointer_type_infoE[4] = { 0 };\nint main(void) { return 0; }\n' > vtable.c
printf '__attribute__((visibility("hidden"))) void __cxa_throw(void) {}\nint main(void) { __cxa_throw(); return 0; }\n' > hidden.c
printf 'void __cxa_throw(void) {}\n' > throw-member.c
printf 'void __cxa_uncaught_exceptions(void) {}\n' > back-member.c
printf '__attribute__((visibility("hidden"))) void *_ZTVN10__cxxabiv119__pointer_type_infoE[4] = { 0 };\n' > hidden-member.c
printf '__attribute__((visibility("hidden"))) void __cxa_throw(void) {}\n__attribute__((visibility("hidden"))) void __gxx_personality_v0(void) {}\nint main(void) { __cxa_throw(); __gxx_personality_v0(); return 0; }\n' > codex.c
printf 'extern void *_ZTVN10__cxxabiv119__pointer_type_infoE[];\nint main(void) { return _ZTVN10__cxxabiv119__pointer_type_infoE[0] != 0; }\n' > withrecaulk.c
build throws.c -o src/bin/throws
build backfills.c -o src/bin/backfills
build vtable.c -o src/bin/vtable
build hidden.c -o src/bin/hidden
build codex.c -o src/bin/codex
pin="$(sed -n 's/^RECAULK_VERSION=//p' "$here/../scripts/recaulk.pin")"
sh "$here/../scripts/fetch_product_pkg.sh" recaulk "$pin" "$w/recaulk" > /dev/null 2>&1 || fail "cannot fetch Recaulk $pin"
build withrecaulk.c "$w/recaulk/lib/librecaulk.a" -lc++abi -o src/bin/withrecaulk
build -c throw-member.c -o throw-member.o
build -c back-member.c -o back-member.o
"$AR" rcs src/lib/libthrow.a throw-member.o
"$AR" rcs src/lib/libback.a back-member.o
build -c hidden-member.c -o hidden-member.o
"$AR" rcs src/lib/libhidden.a hidden-member.o

stub() {  # $1 = stub name, $2 = install name
  printf 'void %s(void) {}\n' "$1" > "stubs/$1.c"
  build -dynamiclib -install_name "$2" "stubs/$1.c" -o "stubs/$1.dylib"
}
stub sys /usr/lib/libc++abi.dylib
stub rpath1 @rpath/libc++abi.1.dylib
stub loader1 @loader_path/libc++abi.1.dylib
stub executable1 @executable_path/../rpath/libc++abi.1.dylib
stub invalid1 @executable_path/../invalid/libc++abi.1.dylib
stub tree1 /usr/local/mavergreen/libcxx22/lib/libc++abi.1.dylib
stub rpath0 @rpath/libc++abi.dylib
stub vendor1 /opt/vendor/lib/libc++abi.1.dylib
stub shadow1 '/opt/vendor bundle/libcxx22/lib/libc++abi.1.dylib'
stub rpath2 @rpath/libc++abi.2.dylib
printf 'void sys(void); void rpath1(void); void loader1(void); void tree1(void);\nint main(void) { sys(); rpath1(); loader1(); tree1(); return 0; }\n' > ok.c
build ok.c stubs/sys.dylib stubs/rpath1.dylib stubs/loader1.dylib stubs/tree1.dylib -o src/bin/okloads
printf 'void rpath0(void);\nint main(void) { rpath0(); return 0; }\n' > rpathbad.c
build rpathbad.c stubs/rpath0.dylib -o src/bin/rpathbad
printf 'void vendor1(void);\nint main(void) { vendor1(); return 0; }\n' > second.c
build second.c stubs/vendor1.dylib -o src/bin/second
printf 'void shadow1(void);\nint main(void) { shadow1(); return 0; }\n' > shadow.c
build shadow.c stubs/shadow1.dylib -o src/bin/shadow
printf 'void reex(void) {}\n' > reex.c
build -dynamiclib -install_name @rpath/libreex.dylib reex.c -Wl,-reexport_library,stubs/rpath2.dylib -o src/lib/reex.dylib

printf '#ifndef __x86_64__\nvoid __cxa_throw(void) {}\n#endif\nint main(void) { return 0; }\n' > fat.c
build fat.c -o fat-x86_64
# platform: the second slice is an i386 object, the one every host's clang22 builds (10.9's native
#           clang22 targets x86_64 only and links no i386).
build -target i386-apple-macos10.9 -c fat.c -o fat-other
"$LIPO" -create fat-x86_64 fat-other -output src/bin/fat

( cd src && tar -czf "$w/dist/t-1.0.0-mavericks.1.tgz" bin lib ) || exit 1

facts="$(sh "$AF" "$w/dist" 1.0.0-mavericks.1 "$w" 2>"$w/err")" || fail "artifact-facts failed: $(cat "$w/err")"
has() { printf '%s\n' "$facts" | grep -qxF "$1" || fail "$2 -- want '$1' in: $facts"; }
lacks() { printf '%s\n' "$facts" | grep -q "$1" && fail "$2 -- got: $(printf '%s\n' "$facts" | grep "$1")"; return 0; }
T=t-1.0.0-mavericks.1.tgz

has "cxxabi-defines $T bin/throws x86_64 ___cxa_throw visible" "a program defining ___cxa_throw fails"
lacks "^cxxabi-defines $T bin/backfills " "Recaulk's back-fills alone pass"
has "cxxabi-defines $T bin/vtable x86_64 __ZTVN10__cxxabiv119__pointer_type_infoE visible" "a program visibly defining a pointer-catch vtable fails: only libcxx22's runtime may, by declaration"
has "cxxabi-defines $T bin/hidden x86_64 ___cxa_throw hidden" "a hidden definition is a second runtime too"
has "cxxabi-defines $T bin/codex x86_64 ___cxa_throw hidden" "codex's shape fails: a whole runtime, hidden"
has "cxxabi-defines $T bin/codex x86_64 ___gxx_personality_v0 hidden" "codex's shape fails: a whole runtime, hidden"
lacks "^cxxabi-defines $T bin/withrecaulk " "a program linked with librecaulk.a (its pointer-catch vtables hidden) passes"
has "cxxabi-defines $T lib/libthrow.a x86_64 ___cxa_throw visible" "a shipped archive is judged by its members' definitions"
lacks "^cxxabi-defines $T lib/libback.a " "a shipped archive of back-fills passes on the allow-list alone"
lacks "^cxxabi-defines $T lib/libhidden.a " "an archive member's hidden pointer-catch vtable, as librecaulk.a's, passes"
lacks "^cxxabi-loads $T bin/okloads " "/usr/lib/libc++abi.dylib and libcxx22's runtime are allowed loads"
has "cxxabi-loads $T bin/rpathbad x86_64 @rpath/libc++abi.dylib" "an @rpath libc++abi other than libcxx22's fails"
has "cxxabi-loads $T bin/second x86_64 /opt/vendor/lib/libc++abi.1.dylib" "loading a second libc++abi fails"
has "cxxabi-loads $T bin/shadow x86_64 /opt/vendor%20bundle/libcxx22/lib/libc++abi.1.dylib" "a private libcxx22 path is also a second runtime"
has "cxxabi-loads $T lib/reex.dylib x86_64 @rpath/libc++abi.2.dylib" "a re-exported libc++abi is a load"
lacks "^cxxabi-loads $T lib/reex.dylib .*libreex" "a dylib's own install name is not a load"
has "cxxabi-defines $T bin/fat i386 ___cxa_throw visible" "a definition in one slice of a fat binary fails"
lacks "^cxxabi-defines $T bin/fat x86_64 " "each slice is judged on its own"
has end-of-facts "a run that read every Mach-O ends its stream"
out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" && fail "a release carrying these fails conformance: $out"
printf '%s\n' "$out" | grep -q '^conformance: cxxabi: ' || fail "the failure is cxxabi's: $out"

# spec: scripts/artifact-facts.sh -- resolve only the loader-relative target physically selected in the installed package volume.
prefix="$w/pkg-root/usr/local/mavergreen"
mkdir -p "$prefix/private/bin" "$prefix/libcxx22/lib" "$prefix/linked/bin" "$prefix/external/bin" "$w/pkg-dist"
cp -p stubs/loader1.dylib "$prefix/private/bin/libc++abi.1.dylib"
cp -p stubs/loader1.dylib "$prefix/libcxx22/lib/libc++abi.1.dylib"
ln -s ../../libcxx22/lib/libc++abi.1.dylib "$prefix/linked/bin/libc++abi.1.dylib"
for folder in "$prefix/private/bin" "$prefix/libcxx22/lib" "$prefix/linked/bin" "$prefix/external/bin";do
  cp -p src/bin/okloads "$folder/tool"
done
# spec: scripts/artifact-facts.sh -- a loader-relative lookalike needs a same-slice dynamic library.
mkdir -p "$prefix/text/bin" "$prefix/other-arch/bin" "$prefix/system/bin"
printf 'not a dylib\n' > "$prefix/text/bin/libc++abi.1.dylib"
ln -s /usr/lib/libc++abi.dylib "$prefix/system/bin/libc++abi.1.dylib"
printf 'void loader1(void); void depends(void) { loader1(); }\n' > loader-depending.c
build -dynamiclib loader-depending.c stubs/loader1.dylib -o "$prefix/private/bin/loader-depending.dylib"
# platform: the pinned Linux and Mavericks linkers both emit an empty arm64 dylib without an arm64 compiler backend or SDK.
"$CL/bin/ld64.lld" -dylib -arch arm64 -platform_version macos 11.0 11.3 -install_name @loader_path/libc++abi.1.dylib \
  -o "$prefix/other-arch/bin/libc++abi.1.dylib"
for folder in "$prefix/text/bin" "$prefix/other-arch/bin" "$prefix/system/bin";do
  cp -p src/bin/okloads "$folder/tool"
done
# spec: scripts/artifact-facts.sh -- a real executable's first packaged run path selects its runtime.
mkdir -p "$prefix/private/rpath" "$prefix/linked/rpath" "$prefix/private/invalid"
cp -p stubs/rpath1.dylib "$prefix/private/rpath/libc++abi.1.dylib"
ln -s ../../libcxx22/lib/libc++abi.1.dylib "$prefix/linked/rpath/libc++abi.1.dylib"
printf 'not a dylib\n' > "$prefix/private/invalid/libc++abi.1.dylib"
printf 'void rpath1(void); int main(void) { rpath1(); return 0; }\n' > ordered.c
printf 'void rpath1(void); void depends(void) { rpath1(); }\n' > depending.c
build ordered.c stubs/rpath1.dylib -Wl,-rpath,@loader_path/../rpath -Wl,-rpath,/opt/unmeasured/example -o "$prefix/private/bin/ordered"
build ordered.c stubs/rpath1.dylib -Wl,-rpath,@executable_path/../rpath -o "$prefix/linked/bin/ordered"
build ordered.c stubs/rpath1.dylib -Wl,-rpath,/opt/unmeasured/example -Wl,-rpath,@loader_path/../rpath -o "$prefix/private/bin/external-first"
build ordered.c stubs/rpath1.dylib -Wl,-rpath,@loader_path/../invalid -Wl,-rpath,@loader_path/../rpath -o "$prefix/private/bin/invalid-first"
build depending.c stubs/rpath1.dylib -dynamiclib -Wl,-rpath,@loader_path/../rpath -o "$prefix/private/bin/depending.dylib"

# spec: scripts/artifact-facts.sh -- a direct executable path uses the measured executable, even without LC_RPATH.
printf 'void executable1(void); int main(void) { executable1(); return 0; }\n' > executable.c
printf 'void executable1(void); void depends(void) { executable1(); }\n' > executable-depending.c
printf 'void invalid1(void); int main(void) { invalid1(); return 0; }\n' > invalid.c
for folder in "$prefix/private" "$prefix/linked" "$prefix/external"; do
  build executable.c stubs/executable1.dylib -o "$folder/bin/direct"
done
build executable-depending.c stubs/executable1.dylib -dynamiclib -o "$prefix/private/bin/direct-depending.dylib"
build invalid.c stubs/invalid1.dylib -o "$prefix/private/bin/direct-invalid"

SOURCE_DATE_EPOCH=1700000000 sh "$here/../scripts/build_component_pkg.sh" --root "$w/pkg-root" --identifier dev.mavergreen.fixture \
  --version 1.0 --install-location / --out "$w/pkg-dist/concrete.pkg" > "$w/pkg.log" 2>&1 || fail "build the loader-relative pkg: $(cat "$w/pkg.log")"
facts=$(sh "$AF" "$w/pkg-dist" 1.0 "$w" 2> "$w/err") || fail "read the loader-relative pkg: $(cat "$w/err")"
has 'cxxabi-loads concrete.pkg usr/local/mavergreen/private/bin/tool x86_64 @loader_path/libc++abi.1.dylib' \
  'the packaged loader-relative private copy is a second runtime'
has 'cxxabi-loads concrete.pkg usr/local/mavergreen/private/bin/ordered x86_64 @rpath/libc++abi.1.dylib' \
  'the private dylib from the executable first run path is a second runtime'
has 'cxxabi-loads concrete.pkg usr/local/mavergreen/private/bin/direct x86_64 @executable_path/../rpath/libc++abi.1.dylib' \
  'a directly selected private dylib is a second runtime'
lacks '^cxxabi-loads concrete.pkg usr/local/mavergreen/text/bin/tool ' \
  'loader-relative text does not establish a selected runtime'
lacks '^cxxabi-loads concrete.pkg usr/local/mavergreen/other-arch/bin/tool ' \
  'an arm64-only loader-relative dylib does not establish an x86_64 runtime'
has 'cxxabi-loads concrete.pkg usr/local/mavergreen/private/bin/loader-depending.dylib x86_64 @loader_path/libc++abi.1.dylib' \
  'a dylib may resolve a package-owned same-slice loader-relative runtime'
lacks '^cxxabi-loads concrete.pkg usr/local/mavergreen/system/bin/tool ' \
  'the canonical system runtime alias stays accepted'
[ "$(printf '%s\n' "$facts" | grep -c '^cxxabi-loads ')" = 4 ] ||
  fail 'registered aliases, invalid or external targets and inherited paths are not additional runtime findings'
out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" && fail "a selected second runtime passes conformance: $out"
printf '%s\n' "$out" | awk '/^conformance: cxxabi: / && index($0, "/private/bin/direct (x86_64), which loads @executable_path/") {n++} END {exit n!=1}' ||
  fail "ordinary conformance did not name exactly one direct-load finding: $out"

printf 'void x(void) {}\n' > plain.c
mkdir -p plain/bin plain-dist
build plain.c -dynamiclib -o plain/bin/plain.dylib
( cd plain && tar -czf "$w/plain-dist/p.tgz" bin ) || exit 1
nofacts="$(NM=/nonexistent/nm sh "$AF" "$w/plain-dist" 1.0.0-mavericks.1 "$w" 2>/dev/null)" \
  && fail "a Mach-O with no NM to read it must abort: $nofacts"
printf '%s\n' "$nofacts" | grep -q '^abort .*NM.*/nonexistent/nm' || fail "the abort record names NM: $nofacts"
printf '%s\n' "$nofacts" | grep -qx end-of-facts && fail "an aborted stream carries no end-of-facts"

mkdir -p fakebin
printf '#!/bin/sh\ncase "$*" in *plain.dylib*) echo "nm: broke" >&2; exit 1 ;; esac\nexec nm "$@"\n' > fakebin/nm
chmod +x fakebin/nm
nofacts="$(NM="$w/fakebin/nm" sh "$AF" "$w/plain-dist" 1.0.0-mavericks.1 "$w" 2>/dev/null)" \
  && fail "an NM that fails on a shipped Mach-O must abort: $nofacts"
printf '%s\n' "$nofacts" | grep -q '^abort .*plain.dylib' || fail "the abort record names the file NM could not read: $nofacts"

nomachinery="$(MAVERGREEN_RELEASES="file://$w/no-releases" MAVERGREEN_PKG_CACHE="$w/no-cache" sh "$AF" "$w/plain-dist" 1.0.0-mavericks.1 "$w" 2>&1)" \
  || fail "a Mach-O with no C++ runtime machinery never fetches Recaulk (the fixture release URL fails if touched): $nomachinery"
printf '%s\n' "$nomachinery" | grep -qx end-of-facts || fail "a Mach-O with no machinery ends its stream: $nomachinery"
mkdir -p throws-dist
( cd src && tar -czf "$w/throws-dist/t.tgz" bin/throws ) || exit 1
nofacts="$(MAVERGREEN_RELEASES="file://$w/no-releases" MAVERGREEN_PKG_CACHE="$w/no-cache" sh "$AF" "$w/throws-dist" 1.0.0-mavericks.1 "$w" 2>/dev/null)" \
  && fail "no allow-list, no facts: $nofacts"
printf '%s\n' "$nofacts" | grep -q '^abort cxxabi allow-list unavailable: ' || fail "a failed Recaulk fetch aborts naming the allow-list: $nofacts"
printf '%s\n' "$nofacts" | sh "$S" >/dev/null 2>&1 && fail "an aborted stream never passes conformance"

mkdir -p txt-src txt-dist; echo x > txt-src/f
( cd txt-src && tar -czf "$w/txt-dist/x.tgz" f ) || exit 1
txtfacts="$(NM=/nonexistent/nm MAVERGREEN_RELEASES="file://$w/no-releases" MAVERGREEN_PKG_CACHE="$w/no-cache" sh "$AF" "$w/txt-dist" 1.0.0-mavericks.1 "$w" 2>&1)" \
  || fail "a release with no Mach-O needs neither NM nor the allow-list: $txtfacts"

# spec: scripts/artifact-facts.sh -- finding, identifying and hashing every shipped Mach-O must finish before the facts stream can end.
mkdir "$w/failed-native-tools"
for tool in find od shasum;do
 command -v "$tool" > "$w/failed-native-tools/$tool.real"
done
cat > "$w/failed-native-tools/wrapper" <<'TOOL'
#!/bin/sh
set -eu
tool=${0##*/}
IFS= read -r real < "$0.real"
case "$FAIL_NATIVE_STAGE:$tool" in
 census:find)
  if [ "$*" = '. -type f' ];then printf './ordinary-data\n';exit 7;fi;;
 header:od)
  if [ "${1:-}" = -An ] && [ "${2:-}" = -tx1 ];then exit 7;fi;;
 digest:shasum)
  if [ "${1:-}" = -a ] && [ "${2:-}" = 256 ];then exit 7;fi;;
esac
exec "$real" "$@"
TOOL
for tool in find od shasum;do
 cp "$w/failed-native-tools/wrapper" "$w/failed-native-tools/$tool"
 chmod +x "$w/failed-native-tools/$tool"
done
printf 'ordinary data\n' > plain/ordinary-data
(cd plain && tar -czf "$w/plain-dist/p.tgz" .) || exit 1
sh "$AF" "$w/plain-dist" 1.0.0-mavericks.1 "$w" > "$w/native-complete.facts"
sh "$S" < "$w/native-complete.facts" >/dev/null
regression=0
for premature in census header digest;do
 rc=0
 PATH="$w/failed-native-tools:$PATH" FAIL_NATIVE_STAGE="$premature" \
  sh "$AF" "$w/plain-dist" 1.0.0-mavericks.1 "$w" > "$w/$premature.facts" 2> "$w/$premature.err" || rc=$?
 case "$premature" in
  census) expected='abort cannot enumerate native-file candidates in p.tgz';;
  header) expected='abort cannot read the Mach-O header of p.tgz:bin/plain.dylib';;
  digest) expected='abort cannot hash the Mach-O file p.tgz:bin/plain.dylib';;
 esac
 check_rc=0
 sh "$S" < "$w/$premature.facts" > "$w/$premature.check" 2>&1 || check_rc=$?
 if [ "$rc" -ne 1 ] || ! grep -qxF "$expected" "$w/$premature.facts" ||
    grep -qxF end-of-facts "$w/$premature.facts" || [ "$check_rc" -eq 0 ];then
  printf 'FAIL: %s failure left producer exit %s and conformance exit %s\n' "$premature" "$rc" "$check_rc"
  cat "$w/$premature.facts"
  regression=1
 fi
done
[ "$regression" = 0 ]

echo "PASS: artifact-facts-cxxabi"
