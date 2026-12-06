#!/bin/sh
# platform: host-agnostic
#   usage: cc-env.sh [--sh] [--arch i386|x86_64|arm64] [--clang22 PREFIX] [--sdk SDK] [CLANG22_PIN_DIR]
#          Prints the environment a script-driven C/C++ build (an upstream configure, a Makefile) of
#          one arch of a Mavergreen product needs, one NAME=VALUE line each, for "$GITHUB_ENV"; with
#          --sh, as `export NAME='VALUE'` lines for eval. The compilers and tools are
#          fetch_clang22.sh CLANG22_PIN_DIR's (default: shipyard's own components/clang22), the SDK
#          fetch_sdk.sh --arch ARCH's, and the floor shipyard_sdk_floor ARCH's (sdk-pins.sh); --clang22
#          and --sdk name the first two instead. --arch defaults to x86_64. The lines:
#            CC CXX                       clang22's clang and clang++
#            AR RANLIB NM STRIP LIPO OTOOL INSTALL_NAME_TOOL STRINGS    clang22's llvm- tools
#            SDKROOT MACOSX_DEPLOYMENT_TARGET           the arch's pinned SDK, and its floor
#            CFLAGS CXXFLAGS LDFLAGS      --target=ARCH-apple-macosFLOOR -isysroot SDKROOT
#          x86_64 keeps clang22's default config, whose clang.cfg links Recaulk. arm64 adds
#          --no-default-config to all three, -fuse-ld=lld --ld-path=<clang22>/bin/ld64.lld to LDFLAGS,
#          and -nostdinc++ -isystem SDKROOT/usr/include/c++/v1 (the SDK's own libc++ headers) to
#          CXXFLAGS. An arch sdk-pins.sh has no floor for (i386, today) is refused naming that rule,
#          and arm64 is refused on Mac OS X 10.9, whose clang22 has no AArch64 backend. A path holding
#          whitespace is refused (a build splits flags on it). Exit 1 on a refused arch, a part that
#          cannot be fetched or lacks a tool; 2 on a usage error. CC_ENV_MODE replaces
#          mavericks_mode.sh's answer (test-only).
set -eu
S="$(cd "$(dirname "$0")" && pwd)"
die() { echo "cc-env: $*" >&2; exit 1; }
usage() { echo "usage: cc-env.sh [--sh] [--arch i386|x86_64|arm64] [--clang22 PREFIX] [--sdk SDK] [CLANG22_PIN_DIR]" >&2; exit 2; }
SH=""; CL=""; SDK=""; ARCH=x86_64
while [ $# -gt 0 ]; do
  case "$1" in
    --sh) SH=1; shift ;;
    --arch)
      [ $# -ge 2 ] || usage
      case "$2" in i386|x86_64|arm64) ARCH=$2 ;; *) usage ;; esac
      shift 2 ;;
    --clang22|--sdk)
      [ $# -ge 2 ] && [ -n "$2" ] || usage
      case "$1" in --clang22) CL=$2 ;; --sdk) SDK=$2 ;; esac
      shift 2 ;;
    --) shift; break ;;
    -*) usage ;;
    *) break ;;
  esac
done
[ $# -le 1 ] || usage
CPIN="${1:-$S/../components/clang22}"
[ -d "$CPIN" ] || { echo "cc-env: $CPIN is not a components/clang22 directory" >&2; exit 2; }
. "$S/sdk-pins.sh"
FLOOR="$(shipyard_sdk_floor "$ARCH")" || die "sdk-pins.sh has no $ARCH rule (shipyard_sdk_floor $ARCH names no floor), so shipyard cannot build $ARCH yet"
MODE="${CC_ENV_MODE:-}"
[ -n "$MODE" ] || MODE="$(sh "$S/mavericks_mode.sh")" || die "mavericks_mode.sh could not name this host"
if [ "$ARCH" = arm64 ] && [ "$MODE" = mavericks ]; then
  die "arm64 is not built on Mac OS X 10.9: its clang22 has no AArch64 backend; build arm64 on Linux or a modern Mac"
fi
[ -n "$CL" ] || CL="$(sh "$S/fetch_clang22.sh" "$CPIN")" || die "fetch_clang22.sh could not provide the pinned clang22"
[ -n "$SDK" ] || SDK="$(sh "$S/fetch_sdk.sh" --arch "$ARCH")" || die "fetch_sdk.sh could not provide the $ARCH SDK"
for p in "$CL" "$SDK"; do
  case "$p" in *[[:space:]]*) die "$p holds whitespace, which a build would split inside its flags" ;; esac
done
for t in clang clang++ llvm-ar llvm-ranlib llvm-nm llvm-strip llvm-lipo llvm-otool llvm-install-name-tool llvm-strings; do
  [ -x "$CL/bin/$t" ] || die "$CL has no bin/$t"
done
[ "$ARCH" != arm64 ] || [ -x "$CL/bin/ld64.lld" ] || die "$CL has no bin/ld64.lld, which links arm64"
[ -d "$SDK/usr/include" ] || die "$SDK is not an SDK (no usr/include)"
line() {
  if [ -n "$SH" ]; then
    printf "export %s='%s'\n" "$1" "$(printf '%s' "$2" | sed "s/'/'\\\\''/g")"
  else
    printf '%s=%s\n' "$1" "$2"
  fi
}
FLAGS="--target=$ARCH-apple-macos$FLOOR -isysroot $SDK"
CXXEXTRA=""; LDEXTRA=""
if [ "$ARCH" = arm64 ]; then
  FLAGS="--no-default-config $FLAGS"
  CXXEXTRA=" -nostdinc++ -isystem $SDK/usr/include/c++/v1"
  LDEXTRA=" -fuse-ld=lld --ld-path=$CL/bin/ld64.lld"
fi
line CC "$CL/bin/clang"
line CXX "$CL/bin/clang++"
line AR "$CL/bin/llvm-ar"
line RANLIB "$CL/bin/llvm-ranlib"
line NM "$CL/bin/llvm-nm"
line STRIP "$CL/bin/llvm-strip"
line LIPO "$CL/bin/llvm-lipo"
line OTOOL "$CL/bin/llvm-otool"
line INSTALL_NAME_TOOL "$CL/bin/llvm-install-name-tool"
line STRINGS "$CL/bin/llvm-strings"
line SDKROOT "$SDK"
line MACOSX_DEPLOYMENT_TARGET "$FLOOR"
line CFLAGS "$FLAGS"
line CXXFLAGS "$FLAGS$CXXEXTRA"
line LDFLAGS "$FLAGS$LDEXTRA"
