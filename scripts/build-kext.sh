#!/bin/sh
# platform: host-agnostic -- clang22 compiles against the 10.9 SDK's Kernel.framework, and cctools' ld64 links, on any host
#   usage: build-kext.sh --name NAME --src DIR --include DIR --version YYYYMMDD.N --version-macro MACRO
#                        --clang22 PREFIX --cctools PREFIX [--sdk SDK] OUT [-- CFLAG...]
#          Builds OUT/NAME.kext, an x86_64 kext for 10.9's kernel, from DIR/*.c and DIR/*.cpp (--src), leaving the
#          objects in OUT/obj.
#          --include is one more header directory. --version is the release; the kext's CFBundleVersion is that as
#          YYMM.DD.N, and MACRO is defined as the same string for the sources. DIR/Info.plist.in is the bundle's
#          Info.plist, with @RELEASE@ and @BUNDLE_VERSION@ replaced. --clang22 is fetch_clang22.sh's prefix, --cctools
#          fetch_cctools.sh's, and --sdk a 10.9 SDK (default: fetch_sdk.sh's). Each CFLAG goes to every compile.
#          C++ sources compile with clang++ and -std=gnu++11 -fno-rtti -fno-exceptions -fapple-kext, and link -lkmodc++ -lcc_kext.
#          The same inputs at the same paths give the same bytes: __FILE__ puts --src, as given, in a panic string.
#          Exit 1 on a refused version or input or a failed build, 2 on a usage error.
#          Callers: Recaulk (RecaulkKPI.kext) and Ringbuoy (Ringbuoy.kext), which are C, and hypervisor (IOKit C++).
#          magic-trackpad2 builds its own (cmake/mavericks_kext.cmake). Revisit if its build leaves CMake.
# spec: tests/build-kext-test.sh
set -eu
S="$(cd "$(dirname "$0")" && pwd)"
die() { echo "build-kext: $*" >&2; exit 1; }
usage() {
  [ $# -eq 0 ] || echo "build-kext: $*" >&2
  echo "usage: build-kext.sh --name NAME --src DIR --include DIR --version YYYYMMDD.N --version-macro MACRO --clang22 PREFIX --cctools PREFIX [--sdk SDK] OUT [-- CFLAG...]" >&2
  exit 2
}
NAME=; SRC=; INC=; VERSION=; MACRO=; CL=; CCT=; SDK=
while [ $# -gt 0 ]; do
  case "$1" in
    --name|--src|--include|--version|--version-macro|--clang22|--cctools|--sdk)
      [ $# -ge 2 ] || usage "$1 needs a value"
      case "$1" in
        --name) NAME=$2 ;; --src) SRC=$2 ;; --include) INC=$2 ;; --version) VERSION=$2 ;; --version-macro) MACRO=$2 ;;
        --clang22) CL=$2 ;; --cctools) CCT=$2 ;; --sdk) SDK=$2 ;;
      esac
      shift 2 ;;
    -*) usage "unknown option $1" ;;
    *) break ;;
  esac
done
for o in "--name=$NAME" "--src=$SRC" "--include=$INC" "--version=$VERSION" "--version-macro=$MACRO" "--clang22=$CL" "--cctools=$CCT"; do
  [ -n "${o#*=}" ] || usage "${o%%=*} is required"
done
case "$NAME" in .*|*[!A-Za-z0-9._-]*) usage "--name '$NAME' is not a bundle name" ;; esac
case "$MACRO" in [0-9]*|*[!A-Za-z0-9_]*) usage "--version-macro '$MACRO' is not a C identifier" ;; esac
[ $# -ge 1 ] && [ -n "$1" ] || usage "OUT is required"
OUT=$1; shift
if [ $# -gt 0 ]; then [ "$1" = -- ] || usage "unexpected argument $1"; shift; fi

# platform: OSKext parses CFBundleVersion as at most 4, 2 and 2 digits (xnu-2422.115.4 libkern/OSKextVersion.c), so
#           YYYYMMDD.N becomes YYMM.DD.N, which orders the same
BV="$(printf '%s\n' "$VERSION" | sed -n 's/^20\([0-9][0-9]\)\([01][0-9]\)\([0-3][0-9]\)\.\([1-9][0-9]\{0,1\}\)$/\1\2.\3.\4/p' | sed 's/^0*//; s/\.0\([0-9]\)\./.\1./')"
[ -n "$BV" ] || die "version '$VERSION' is not YYYYMMDD.N (N 1-99, a 21st-century date)"
[ -x "$CL/bin/clang" ] || die "$CL has no bin/clang"
[ -x "$CCT/bin/ld" ] || die "$CCT has no bin/ld"
[ -f "$SRC/Info.plist.in" ] || die "$SRC has no Info.plist.in"
[ -d "$INC" ] || die "$INC is not a directory"
[ -n "$(find "$SRC/." -name . -o -type d -prune -o \( -name '*.c' -o -name '*.cpp' \) -print)" ] || die "$SRC has no .c or .cpp files"
. "$S/sdk-pins.sh"
FLOOR="$(shipyard_sdk_floor x86_64)" || die "sdk-pins.sh names no x86_64 floor"
[ -n "$SDK" ] || SDK="$(sh "$S/fetch_sdk.sh")" || die "fetch_sdk.sh could not provide the 10.9 SDK"
KH="$SDK/System/Library/Frameworks/Kernel.framework/Headers"
[ -d "$KH" ] || die "the SDK has no Kernel.framework headers ($KH)"
K="$OUT/$NAME.kext"
rm -rf "$OUT/obj" "$K"
mkdir -p "$OUT/obj" "$K/Contents/MacOS"
# platform: --no-default-config keeps clang.cfg's userland inputs (archives, frameworks, headers) out of a kext;
#           -fvisibility=hidden leaves exported only what says so
has_cpp=0
for c in "$SRC"/*.c; do
  [ -f "$c" ] || continue
  o="${c##*/}"
  "$CL/bin/clang" --no-default-config "--target=x86_64-apple-macos$FLOOR" "-mmacosx-version-min=$FLOOR" -isysroot "$SDK" \
    -mkernel -nostdinc -fno-builtin -fno-common -fvisibility=hidden "-I$KH" "-I$INC" "$@" \
    -DKERNEL -D__APPLE_CC__=6000 "-D$MACRO=\"$BV\"" -Wall -Wextra -Werror -O2 -c "$c" -o "$OUT/obj/${o%.c}.o" || die "$c did not compile"
done
for cpp in "$SRC"/*.cpp; do
  [ -f "$cpp" ] || continue
  [ -x "$CL/bin/clang++" ] || die "$CL has no bin/clang++ (needed for $cpp)"
  has_cpp=1
  o="${cpp##*/}"
  "$CL/bin/clang++" --no-default-config "--target=x86_64-apple-macos$FLOOR" "-mmacosx-version-min=$FLOOR" -isysroot "$SDK" \
    -mkernel -nostdinc -fno-builtin -fno-common -fvisibility=hidden -std=gnu++11 -fno-rtti -fno-exceptions -fno-use-cxa-atexit -fno-threadsafe-statics -fapple-kext -mllvm -disable-atexit-based-global-dtor-lowering "-I$KH" "-I$INC" "$@" \
    -DKERNEL -D__APPLE_CC__=6000 "-D$MACRO=\"$BV\"" -Wall -Wextra -Werror -Wno-deprecated-register -O2 -c "$cpp" -o "$OUT/obj/${o%.cpp}.o" || die "$cpp did not compile"
done
sed -e "s/@RELEASE@/$VERSION/" -e "s/@BUNDLE_VERSION@/$BV/" "$SRC/Info.plist.in" > "$K/Contents/Info.plist"
# platform: ld64 -kext writes MH_KEXT_BUNDLE, which 10.9's kxld loads; ld64.lld cannot. -nostdlib keeps libSystem out;
#           libkmod supplies _kmod_info's start and stop glue; C++ kexts also need libkmodc++ and libcc_kext
if [ "$has_cpp" = 1 ]; then
  "$CL/bin/clang" --no-default-config "--target=x86_64-apple-macos$FLOOR" "-mmacosx-version-min=$FLOOR" -isysroot "$SDK" \
    -nostdlib -fuse-ld=ld "--ld-path=$CCT/bin/ld" -Wl,-kext "-L$SDK/usr/lib" "$OUT"/obj/*.o -lkmod -lkmodc++ -lcc_kext \
    -o "$K/Contents/MacOS/$NAME" || die "$NAME did not link"
else
  "$CL/bin/clang" --no-default-config "--target=x86_64-apple-macos$FLOOR" "-mmacosx-version-min=$FLOOR" -isysroot "$SDK" \
    -nostdlib -fuse-ld=ld "--ld-path=$CCT/bin/ld" -Wl,-kext "-L$SDK/usr/lib" "$OUT"/obj/*.o -lkmod \
    -o "$K/Contents/MacOS/$NAME" || die "$NAME did not link"
fi
