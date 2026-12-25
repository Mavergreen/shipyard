#!/bin/sh
# platform: host-agnostic
# spec: MavericksToolchain.cmake -- at the end of a top-level configure, every cache entry holding a header directory,
#       library, framework or package directory found in the build host's own places is named once in one warning and
#       in <build>/mavericks-host-paths.txt; what the SDK, the source tree, or a prefix the caller or the project named
#       holds is not, and neither is a program. No find changes (shipyard QUEUE 398).
set -eu
command -v cmake >/dev/null 2>&1 || { echo 'SKIP: toolchain-host-paths needs cmake'; exit 77; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_tmp="${TMPDIR:-/tmp}"
T="$(cd "$(mktemp -d "${_tmp%/}/host-paths.XXXXXX")" && pwd -P)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/shipyard/scripts" "$T/llvm/bin" "$T/project/inc" "$T/clean" "$T/home" \
         "$T/SDK/usr/include" "$T/SDK/usr/lib" "$T/mine/include" "$T/late/include" "$T/late/bin" \
         "$T/dep/lib/cmake/Dep398" "$T/envdep/lib/cmake/Env398" "$T/proj/lib/cmake/Proj398" \
         "$T/direct/lib/cmake/Direct398" "$T/envdir/Envdir398" "$T/inst/include" "$T/dd/include" \
         "$T/stage/usr/local/include" "$T/onpath/bin" "$T/onpath/lib/cmake/Onpath398" \
         "$T/reg/lib/cmake/Reg398" "$T/home/.cmake/packages/Reg398"
cp "$ROOT/MavericksToolchain.cmake" "$T/shipyard/"
printf '#!/bin/sh\nprintf "%%s\\n" "$TEST_SDK"\n' > "$T/shipyard/scripts/fetch_sdk.sh"
printf '#!/bin/sh\nprintf "%%s\\n" "$TEST_LLVM"\n' > "$T/shipyard/scripts/fetch_clang22.sh"
for t in clang clang++ ld64.lld; do printf '#!/bin/sh\n' > "$T/llvm/bin/$t"; chmod 755 "$T/llvm/bin/$t"; done
: > "$T/SDK/usr/include/sdkonly398.h"; : > "$T/SDK/usr/lib/libsdkonly398.tbd"; : > "$T/project/inc/src398.h"
: > "$T/mine/include/mine398.h"; : > "$T/late/include/late398.h"; : > "$T/inst/include/inst398.h"
: > "$T/dd/include/dd398.h"; : > "$T/stage/usr/local/include/staged398.h"
: > "$T/proj/lib/cmake/Proj398/Proj398Config.cmake"; : > "$T/envdir/Envdir398/envdir398-config.cmake"
: > "$T/direct/lib/cmake/Direct398/Direct398Config.cmake"
 : > "$T/dep/lib/cmake/Dep398/Dep398Config.cmake"; : > "$T/envdep/lib/cmake/Env398/Env398Config.cmake"
: > "$T/onpath/lib/cmake/Onpath398/Onpath398Config.cmake"; : > "$T/reg/lib/cmake/Reg398/Reg398Config.cmake"
printf '%s/lib/cmake/Reg398\n' "$T/reg" > "$T/home/.cmake/packages/Reg398/r"
export TEST_SDK="$T/SDK" TEST_LLVM="$T/llvm" TEST_T="$T"

# platform: the build host's own places are not ours to write, so the host side of the proof is a header, a library
#           and a framework the host really has (fuse.h and libfuse.dylib on a Mac with macFUSE, CMake's own prefix
#           among the places looked: pkgsrc's /opt/pkg), when it has any. The stand-ins in $T/onpath (a prefix PATH
#           implies) and the package registry in $HOME are host places every host has.
cmake_prefix="$(printf 'get_filename_component(p "${CMAKE_ROOT}/../.." ABSOLUTE)\nmessage("${p}")\n' > "$T/root.cmake"
                cmake -P "$T/root.cmake" 2>&1)"
host_h=""; host_l=""; host_ld=""; host_f=""
for f in /Library/Frameworks/*.framework; do
  [ -d "$f" ] && { host_f="$(basename "$f" .framework)"; break; }
done
for p in "$cmake_prefix" /usr/local /usr /opt/homebrew /opt/local; do
  if [ -z "$host_h" ] && [ -d "$p/include" ]; then
    for f in "$p"/include/*.h; do
      [ -f "$f" ] && { host_h="${f##*/}"; break; }
    done
  fi
  if [ -z "$host_l" ] && [ -d "$p/lib" ]; then
    for f in "$p"/lib/lib*.a "$p"/lib/lib*.dylib; do
      n="${f##*/lib}"; n="${n%.*}"
      # platform: find_library names libfoo.2.dylib foo, never foo.2, so a dotted name proves nothing
      case "$n" in *.*|'') continue ;; esac
      [ -f "$f" ] && { host_l="$n"; host_ld="$p/lib"; break; }
    done
  fi
done
export HOST_H="$host_h" HOST_L="$host_l" HOST_LD="$host_ld" HOST_F="$host_f"

cat > "$T/project/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.24)
project(host_paths NONE)
set(T "$ENV{TEST_T}")
# spec: header -- found and silent: the SDK, the source tree, -D CMAKE_PREFIX_PATH, a prefix the project appends after
#       the toolchain (its bin on PATH), -D<Pkg>_DIR (LLVM_DIR, SDL3_DIR) and an environment <Pkg>_DIR, <Pkg>_ROOT as -D, as the project's variable and as environment, an explicit CMAKE_INSTALL_PREFIX, a
#       D/../D spelling, CMAKE_FIND_ROOT_PATH's stage/usr/local, and a program on the host.
list(APPEND CMAKE_PREFIX_PATH "${T}/late")
function(want var path)
  if(NOT "${${var}}" STREQUAL "${path}")
    message(FATAL_ERROR "${var} is '${${var}}', want ${path}")
  endif()
endfunction()
find_path(SDK_H sdkonly398.h)
want(SDK_H "$ENV{TEST_SDK}/usr/include")
find_library(SDK_L sdkonly398)
want(SDK_L "$ENV{TEST_SDK}/usr/lib/libsdkonly398.tbd")
find_path(SRC_H src398.h PATHS "${CMAKE_SOURCE_DIR}/inc")
want(SRC_H "${CMAKE_SOURCE_DIR}/inc")
find_path(MINE_H mine398.h)
want(MINE_H "${T}/mine/include")
find_path(LATE_H late398.h)
want(LATE_H "${T}/late/include")
find_package(Dep398 CONFIG REQUIRED)
want(Dep398_DIR "${T}/dep/lib/cmake/Dep398")
find_package(Direct398 CONFIG REQUIRED)
want(Direct398_DIR "${T}/direct/lib/cmake/Direct398")
find_package(Envdir398 CONFIG REQUIRED)
want(Envdir398_DIR "${T}/envdir/Envdir398")
set(Proj398_ROOT "${T}/proj")
find_package(Proj398 CONFIG REQUIRED)
want(Proj398_DIR "${T}/proj/lib/cmake/Proj398")
find_package(Env398 CONFIG REQUIRED)
want(Env398_DIR "${T}/envdep/lib/cmake/Env398")
find_path(INST_H inst398.h)
want(INST_H "${T}/inst/include")
find_path(DD_H dd398.h)
want(DD_H "${T}/dd/include")
find_path(STAGED_H staged398.h)
want(STAGED_H "${T}/stage/usr/local/include")
find_program(SH_PROGRAM sh)
if(NOT SH_PROGRAM)
  message(FATAL_ERROR "no sh on PATH")
endif()
# spec: header -- found and named: a prefix only PATH implies, the package registry, and the host's own header,
#       library (also when PATHS names its directory: a project that means the host's copy names its prefix in
#       CMAKE_PREFIX_PATH instead) and framework.
find_package(Onpath398 CONFIG REQUIRED)
find_package(Reg398 CONFIG REQUIRED)
if(NOT "$ENV{HOST_H}" STREQUAL "")
  find_path(HOST_H_DIR "$ENV{HOST_H}")
endif()
if(NOT "$ENV{HOST_L}" STREQUAL "")
  find_library(HOST_L_PATH "$ENV{HOST_L}")
  find_library(HOST_L_ASKED "$ENV{HOST_L}" PATHS "$ENV{HOST_LD}" NO_DEFAULT_PATH)
endif()
if(NOT "$ENV{HOST_F}" STREQUAL "")
  find_library(HOST_F_PATH "$ENV{HOST_F}")
endif()
CMAKE
cat > "$T/clean/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.24)
project(host_paths_clean NONE)
find_path(SDK_H sdkonly398.h)
CMAKE

unset PKG_CONFIG_LIBDIR CMAKE_PREFIX_PATH
fail() { cat "$T/log"; echo "FAIL: toolchain-host-paths: $*"; exit 1; }
# platform: an environment *_DIR that is no package's (DEVELOPER_DIR) names no prefix: Unrelated398_DIR points at
#           $T/onpath, which must still be reported
HOME="$T/home" PATH="$T/onpath/bin:$T/late/bin:$PATH" Env398_ROOT="$T/envdep" Envdir398_DIR="$T/envdir/Envdir398" \
  Unrelated398_DIR="$T/onpath" \
  cmake -S "$T/project" -B "$T/build" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
    -DCMAKE_PREFIX_PATH="$T/mine;$T/x/../dd" -DDep398_ROOT="$T/dep" -DDirect398_DIR:PATH="$T/direct/lib/cmake/Direct398" -DCMAKE_INSTALL_PREFIX="$T/inst" \
    -DCMAKE_FIND_ROOT_PATH="$T/stage" -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=BOTH > "$T/log" 2>&1 \
  || fail "the configure failed"
L="$T/build/mavericks-host-paths.txt"
[ -f "$L" ] || fail "no $L"
tab="$(printf '\t')"
named() { grep -q "^$1$tab" "$L" || fail "$1 is not named in $L"; }
silent() { ! grep -q "^$1$tab" "$L" || fail "$1 is named in $L: $(grep "^$1$tab" "$L")"; }
for v in SDK_H SDK_L SRC_H MINE_H LATE_H Direct398_DIR Envdir398_DIR Dep398_DIR Proj398_DIR Env398_DIR INST_H DD_H STAGED_H SH_PROGRAM; do silent "$v"; done
named Onpath398_DIR; named Reg398_DIR
[ -z "$host_h" ] || named HOST_H_DIR
[ -z "$host_l" ] || named HOST_L_ASKED
[ -z "$host_f" ] || named HOST_F_PATH
[ "$(grep -c 'these were found on the build host itself' "$T/log")" -eq 1 ] || fail "not one warning"
grep -q "Onpath398_DIR = $T/onpath/lib/cmake/Onpath398" "$T/log" || fail "the warning does not name Onpath398_DIR and its path"
grep -q 'name its prefix in CMAKE_PREFIX_PATH' "$T/log" || fail "the warning does not say how to fix it"
HOME="$T/home" cmake -S "$T/clean" -B "$T/build-clean" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  > "$T/log" 2>&1 || fail "the clean configure failed"
! grep -q 'found on the build host itself' "$T/log" || fail "a clean project is warned"
[ -f "$T/build-clean/mavericks-host-paths.txt" ] && [ ! -s "$T/build-clean/mavericks-host-paths.txt" ] \
  || fail "a clean project's list is not empty"
# spec: header -- CMake before 3.19 skips the detector: CMAKE_VERSION shadowed to 3.18.4 before project(), the
#       toolchain reads it as an older CMake would report itself, and writes no list.
mkdir -p "$T/old"
printf 'cmake_minimum_required(VERSION 3.16)\nset(CMAKE_VERSION 3.18.4)\nproject(host_paths_old NONE)\n' \
  > "$T/old/CMakeLists.txt"
HOME="$T/home" cmake -S "$T/old" -B "$T/build-old" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  > "$T/log" 2>&1 || fail "the configure as CMake 3.18 failed"
[ ! -e "$T/build-old/mavericks-host-paths.txt" ] || fail "CMake 3.18 ran the detector"
echo "host-paths: host header '$host_h', library '$host_l', framework '$host_f'"
echo "PASS: toolchain-host-paths"
