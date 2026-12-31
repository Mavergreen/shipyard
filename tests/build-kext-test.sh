#!/bin/sh
# platform: host-agnostic
#   usage: build-kext-test.sh
# spec: scripts/build-kext.sh header -- a stub clang records its arguments, so this checks what the compiler and linker are
#       asked for, the version map, the bundle's layout, the refusals, and that a rebuild keeps nothing stale. That
#       10.9's kernel loads the result is each product's own test (Ringbuoy's and Recaulk's kext tests on a 10.9 guest).
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/build kext.XXXXXX")
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)
fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; [ ! -f "$T/err" ] || sed 's/^/    | /' "$T/err"; fails=$((fails + 1)); }
KH="$T/sdk/System/Library/Frameworks/Kernel.framework/Headers"
mkdir -p "$T/cl/bin" "$T/cct/bin" "$T/src" "$T/inc" "$KH" "$T/sdk/usr/lib"
cat >"$T/cl/bin/clang" <<'S'
#!/bin/sh
printf 'CALL\n' >>"$STUB_LOG"
out=; prev=
for a in "$@"; do
  printf '%s\n' "$a" >>"$STUB_LOG"
  [ "$prev" != -o ] || out=$a
  case "$a" in */bad.c) echo "bad.c: error" >&2; exit 1 ;; -Wl,-kext) [ -z "${STUB_NO_LINK:-}" ] || { echo "ld: error" >&2; exit 1; } ;; esac
  prev=$a
done
echo built >"$out"
S
chmod +x "$T/cl/bin/clang"
ln -s clang "$T/cl/bin/clang++"
printf '#!/bin/sh\n' >"$T/cct/bin/ld"; chmod +x "$T/cct/bin/ld"
: >"$T/src/a.c"; : >"$T/src/b.c"
printf '<string>@RELEASE@</string>\n<string>@BUNDLE_VERSION@</string>\n' >"$T/src/Info.plist.in"
STUB_LOG="$T/log"; export STUB_LOG
V=20261226.1
build() {  # build ARGS...: the usual options, then ARGS
  : >"$T/log"; rc=0
  sh "$ROOT/scripts/build-kext.sh" --name Demo --src "$T/src" --include "$T/inc" --version "$V" --version-macro DEMO_VERSION \
    --clang22 "$T/cl" --cctools "$T/cct" --sdk "$T/sdk" "$@" >"$T/stdout" 2>"$T/err" || rc=$?
}
asked() {  # asked N ARG: exactly N of the calls carried ARG
  n=$(grep -cxF -- "$2" "$T/log") || :
  [ "$n" = "$1" ] || { fail "$n calls carried $2, want $1"; return 1; }
}

build "$T/out"
K="$T/out/Demo.kext/Contents"
if [ "$rc" = 0 ] && [ -f "$K/MacOS/Demo" ] && [ -f "$T/out/obj/a.o" ] && [ -f "$T/out/obj/b.o" ]; then
  pass 'OUT holds the objects and NAME.kext with its executable'
else fail "build: exit $rc"; fi
[ "$(cat "$K/Info.plist" 2>/dev/null)" = '<string>20261226.1</string>
<string>2612.26.1</string>' ] && pass 'Info.plist carries the release and its OSKext version' || fail 'Info.plist'
if asked 3 CALL && asked 3 --no-default-config && asked 3 --target=x86_64-apple-macos10.9 && asked 3 -isysroot && asked 3 "$T/sdk"; then
  pass 'one compile per source and one link, all for 10.9 against the SDK, with no userland defaults'
fi
if asked 2 -c && asked 2 -mkernel && asked 2 -nostdinc && asked 2 -fvisibility=hidden && asked 2 -DKERNEL && asked 2 "-I$KH" &&
   asked 2 "-I$T/inc" && asked 2 '-DDEMO_VERSION="2612.26.1"' && asked 2 -Werror; then
  pass 'each source is compiled freestanding for the kernel, with the version macro a string'
fi
if asked 1 "--ld-path=$T/cct/bin/ld" && asked 1 -Wl,-kext && asked 1 -nostdlib && asked 1 -lkmod && asked 0 -lkmodc++ && asked 2 "$T/out/obj/a.o" && asked 2 "$T/out/obj/b.o"; then
  pass "cctools' ld links every C object with -kext and libkmod only"
fi

: >"$T/src/c.cpp"
build "$T/out"
if [ "$rc" = 0 ] && [ -f "$T/out/obj/c.o" ] && asked 1 -std=gnu++11 && asked 1 -fno-rtti && asked 1 -fno-exceptions && asked 1 -fno-use-cxa-atexit && asked 1 -fno-threadsafe-statics && asked 1 -fapple-kext && asked 1 -disable-atexit-based-global-dtor-lowering && asked 1 -lkmodc++ && asked 1 -lcc_kext; then
  pass 'C++ sources compile with kernel C++ flags and link libkmodc++ and libcc_kext'
else fail "cpp build: exit $rc"; fi
rm "$T/src/c.cpp"

rm "$T/src/b.c"
build "$T/out" -- '-DPATH="/a b"' -DGATE=14
[ "$rc" = 0 ] && [ ! -e "$T/out/obj/b.o" ] && pass "a rebuild keeps no object of a source that is gone" || fail "stale object: exit $rc"
asked 1 '-DPATH="/a b"' && asked 1 -DGATE=14 && pass 'arguments after -- reach the compiler whole'

: >"$T/src/bad.c"
build "$T/out"
[ "$rc" != 0 ] && [ ! -e "$K/MacOS/Demo" ] && pass 'a source that does not compile fails, leaving no executable from the last build' ||
  fail "bad source: exit $rc"
rm "$T/src/bad.c"
STUB_NO_LINK=1; export STUB_NO_LINK; build "$T/out"; unset STUB_NO_LINK
[ "$rc" = 1 ] && grep -q 'did not link' "$T/err" && pass 'a failed link fails' || fail "failed link: exit $rc, want 1"

for p in 20260105.10=2601.5.10 20000101.1=1.1.1 20261231.99=2612.31.99; do
  V=${p%%=*}; build "$T/out"
  [ "$rc" = 0 ] && grep -qxF "<string>${p#*=}</string>" "$K/Info.plist" && pass "$V becomes ${p#*=}" || fail "$V: exit $rc, want ${p#*=}"
done
for V in 1.2.3 20261226 20261226.0 20261226.100 '20261226.1 x' ''; do
  build "$T/refused"
  [ "$rc" != 0 ] && [ ! -s "$T/log" ] && grep -q YYYYMMDD "$T/err" && pass "version '$V' is refused before anything is compiled" || fail "version '$V' was accepted"
done
V=20261226.1

rc=0; sh "$ROOT/scripts/build-kext.sh" --name Demo "$T/out" 2>"$T/err" || rc=$?
[ "$rc" = 2 ] && grep -q -- --src "$T/err" && pass 'a missing option is a usage error, naming it' || fail "missing option: exit $rc, want 2"
build; [ "$rc" = 2 ] && pass 'a missing OUT is a usage error' || fail "no OUT: exit $rc, want 2"
build --name a/b "$T/out"; [ "$rc" = 2 ] && pass 'a NAME that is a path is a usage error' || fail "bad name: exit $rc, want 2"
mv "$KH" "$KH.x"; build "$T/out"
[ "$rc" = 1 ] && grep -q 'Kernel.framework' "$T/err" && pass 'an SDK with no kernel headers is refused' || fail "no headers: exit $rc, want 1"
mv "$KH.x" "$KH"
for o in --clang22:bin/clang --cctools:bin/ld --include:directory; do
  build "${o%%:*}" "$T/absent" "$T/out"
  [ "$rc" = 1 ] && [ ! -s "$T/log" ] && grep -q "${o#*:}" "$T/err" && pass "a missing ${o%%:*} is refused before anything is compiled" ||
    fail "missing ${o%%:*}: exit $rc, want 1"
done
mkdir -p "$T/empty"; cp "$T/src/Info.plist.in" "$T/empty/"
build --src "$T/empty" "$T/out"
[ "$rc" = 1 ] && [ ! -s "$T/log" ] && grep -q 'no .c or .cpp files' "$T/err" && pass 'a source directory with no C or C++ files is refused' || fail "empty src: exit $rc, want 1"

[ "$fails" = 0 ] || { echo "$fails failed"; exit 1; }
