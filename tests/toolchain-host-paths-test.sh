#!/bin/sh
# platform: host-agnostic
# spec: MavericksToolchain.cmake -- at the end of a top-level configure, every cache entry holding a header directory,
#       library, framework or package directory found in the build host's own places is named once in one warning and
#       in <build>/mavericks-host-paths.txt, and the configure fails, generating nothing; what the SDK, the source tree, or a prefix the caller or the project named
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
         "$T/reg/lib/cmake/Reg398" "$T/home/.cmake/packages/Reg398" "$T/ut/include" "$T/ut/lib" \
         "$T/bra/lib/cmake/Bra398" "$T/later/include" "$T/re" "$T/definst/include" "$T/sysinst" \
         "$T/fe" "$T/pre" "$T/stg/include" "$T/sysp/include" "$T/rel/include" "$T/pol" "$T/stgp"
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
: > "$T/ut/include/ut398.h"; : > "$T/ut/lib/libut398.a"; : > "$T/bra/lib/cmake/Bra398/Bra398Config.cmake"
: > "$T/definst/include/definst398.h"; : > "$T/stg/include/stg398.h"; : > "$T/sysp/include/sysp398.h"
: > "$T/rel/include/rel398.h"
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
# spec: MavericksToolchain.cmake -- found and silent: the SDK, the source tree, -D CMAKE_PREFIX_PATH, a prefix the project appends after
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
# spec: MavericksToolchain.cmake -- found and named: a prefix only PATH implies, the package registry, and the host's own header,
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
# spec: MavericksToolchain.cmake -- an untyped -D that find_library or set(CACHE PATH) retypes stays the caller's; an environment value
#       with an unbalanced [ or a trailing \ hides no variable after it (Bra398_ROOT).
find_library(Ut398_LIB ut398)
want(Ut398_LIB "${T}/ut/lib/libut398.a")
set(Ut398_INC "${Ut398_INC}" CACHE PATH "a path the caller gave")
want(Ut398_INC "${T}/ut/include")
find_package(Bra398 CONFIG REQUIRED)
want(Bra398_DIR "${T}/bra/lib/cmake/Bra398")
CMAKE
cat > "$T/clean/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.24)
project(host_paths_clean NONE)
find_path(SDK_H sdkonly398.h)
CMAKE

unset PKG_CONFIG_LIBDIR CMAKE_PREFIX_PATH
fail() { cat "$T/log"; echo "FAIL: toolchain-host-paths: $*"; exit 1; }
at() { (d="$1"; shift; cd "$d" && "$@"); }  # DIR COMMAND...: the command, run in DIR
bad() {  # WHAT COMMAND...: the command fails on host paths, and generates nothing
  w="$1"; shift
  ! "$@" || fail "$w did not fail"
  grep -q 'these were found on the build host itself' "$T/log" || fail "$w failed, but not on host paths"
  grep -q '^CMake Error' "$T/log" || fail "$w did not say so as an error"
  ! grep -q '^-- Generating done' "$T/log" || fail "$w generated"
}
# platform: an environment *_DIR that is no package's (DEVELOPER_DIR) names no prefix: Unrelated398_DIR points at
#           $T/onpath, which must still be reported
configure() {  # the main project, first configure and reconfigure alike
  env HOME="$T/home" PATH="$T/onpath/bin:$T/late/bin:$PATH" 'AAA398=[' 'AAB398=x\' Bra398_ROOT="$T/bra" \
    Env398_ROOT="$T/envdep" Envdir398_DIR="$T/envdir/Envdir398" Unrelated398_DIR="$T/onpath" cmake "$@" > "$T/log" 2>&1
}
bad "the configure" configure -S "$T/project" -B "$T/build" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  -DCMAKE_PREFIX_PATH="$T/mine;$T/x/../dd" -DDep398_ROOT="$T/dep" -DCMAKE_INSTALL_PREFIX="$T/inst" \
  -DDirect398_DIR:PATH="$T/direct/lib/cmake/Direct398" -DUt398_LIB="$T/ut/lib/libut398.a" -DUt398_INC="$T/ut/include" \
  -DCMAKE_FIND_ROOT_PATH="$T/stage" -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=BOTH
L="$T/build/mavericks-host-paths.txt"
[ -f "$L" ] || fail "no $L"
tab="$(printf '\t')"
named() { grep -q "^$1$tab" "$L" || fail "$1 is not named in $L"; }
silent() { ! grep -q "^$1$tab" "$L" || fail "$1 is named in $L: $(grep "^$1$tab" "$L")"; }
checks() {
  for v in SDK_H SDK_L SRC_H MINE_H LATE_H Direct398_DIR Envdir398_DIR Dep398_DIR Proj398_DIR Env398_DIR INST_H DD_H \
           STAGED_H SH_PROGRAM Ut398_LIB Ut398_INC Bra398_DIR; do silent "$v"; done
  named Onpath398_DIR; named Reg398_DIR
  [ -z "$host_h" ] || named HOST_H_DIR
  [ -z "$host_l" ] || named HOST_L_ASKED
  [ -z "$host_f" ] || named HOST_F_PATH
}
checks
sort "$L" > "$T/first"
[ "$(grep -c 'these were found on the build host itself' "$T/log")" -eq 1 ] || fail "not one error"
grep -q "Onpath398_DIR = $T/onpath/lib/cmake/Onpath398" "$T/log" || fail "the error does not name Onpath398_DIR and its path"
grep -q "named by -DCMAKE_PREFIX_PATH=$T/onpath\$" "$T/log" || fail "the error does not name Onpath398_DIR's prefix"
grep -q "\-DCMAKE_PREFIX_PATH=\"$T/mine;$T/x/../dd;.*$T/onpath" "$T/log" \
  || fail "the error's -D does not keep the caller's prefixes and add the host's"
# spec: MavericksToolchain.cmake -- a reconfigure reports what the first configure reported, -D values from it included
bad "the reconfigure" configure "$T/build"
checks
sort "$L" | cmp -s - "$T/first" || fail "the reconfigure's list differs: $(sort "$L" | diff "$T/first" -)"

# spec: MavericksToolchain.cmake -- a value given with -D on a later configure is the caller's from then on, and CMake's default
#       install prefix (here a project's own default, through CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT) never
#       becomes a named prefix on a reconfigure.
cat > "$T/re/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.24)
project(host_paths_re NONE)
set(T "$ENV{TEST_T}")
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${T}/definst" CACHE PATH "the project's default" FORCE)
endif()
find_path(DEF_H definst398.h PATHS "${T}/definst/include" NO_DEFAULT_PATH)
set(Later398_INC "" CACHE PATH "a path a later configure gives")
CMAKE
re() { HOME="$T/home" cmake "$@" > "$T/log" 2>&1; }
L="$T/build-re/mavericks-host-paths.txt"
bad "configuring re" re -S "$T/re" -B "$T/build-re" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake"
named DEF_H
bad "reconfiguring re" re "$T/build-re"
named DEF_H
bad "reconfiguring re with Later398_INC" re "$T/build-re" -DLater398_INC="$T/later/include"
named DEF_H; silent Later398_INC
bad "reconfiguring re again" re "$T/build-re"
named DEF_H; silent Later398_INC

# spec: MavericksToolchain.cmake -- an install prefix of /, /usr or /usr/local, even an explicit one, says where to install, not where
#       to look: a host header under the one given is still reported.
h4=""; p4=""
for p in /usr/local /usr; do
  for f in "$p"/include/*.h; do [ -f "$f" ] && { h4="${f##*/}"; p4="$p"; break 2; }; done
done
if [ -n "$h4" ]; then
  printf 'cmake_minimum_required(VERSION 3.24)\nproject(host_paths_sysinst NONE)\nfind_path(SYS_H %s)\n' "$h4" \
    > "$T/sysinst/CMakeLists.txt"
  L="$T/build-sysinst/mavericks-host-paths.txt"
  bad "configuring sysinst" re -S "$T/sysinst" -B "$T/build-sysinst" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
    -DCMAKE_INSTALL_PREFIX="$p4"
  named SYS_H
fi
HOME="$T/home" cmake -S "$T/clean" -B "$T/build-clean" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  > "$T/log" 2>&1 || fail "the clean configure failed"
! grep -q 'found on the build host itself' "$T/log" || fail "a clean project is warned"
[ -f "$T/build-clean/mavericks-host-paths.txt" ] && [ ! -s "$T/build-clean/mavericks-host-paths.txt" ] \
  || fail "a clean project's list is not empty"
# spec: MavericksToolchain.cmake -- CMake before 3.19 skips the detector: CMAKE_VERSION shadowed to 3.18.4 before project(), the
#       toolchain reads it as an older CMake would report itself, and writes no list.
mkdir -p "$T/old"
printf 'cmake_minimum_required(VERSION 3.16)\nset(CMAKE_VERSION 3.18.4)\nproject(host_paths_old NONE)\n' \
  > "$T/old/CMakeLists.txt"
HOME="$T/home" cmake -S "$T/old" -B "$T/build-old" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  > "$T/log" 2>&1 || fail "the configure as CMake 3.18 failed"
[ ! -e "$T/build-old/mavericks-host-paths.txt" ] || fail "CMake 3.18 ran the detector"
# spec: MavericksToolchain.cmake -- what -D named is kept even when that configure fails, and a later configure still fails on
#       what remains.
cat > "$T/fe/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.24)
project(host_paths_fe NONE)
find_package(Direct398 CONFIG REQUIRED)
if("$ENV{FE398_FAIL}")
  message(FATAL_ERROR "fe398 fails on purpose")
endif()
find_package(Onpath398 CONFIG REQUIRED)
CMAKE
fe() { env HOME="$T/home" PATH="$T/onpath/bin:$PATH" "$@" > "$T/log" 2>&1; }
L="$T/build-fe/mavericks-host-paths.txt"
! fe FE398_FAIL=1 cmake -S "$T/fe" -B "$T/build-fe" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  -DDirect398_DIR:PATH="$T/direct/lib/cmake/Direct398" || fail "the failing configure did not fail"
bad "the configure after a failed one" fe cmake "$T/build-fe"
named Onpath398_DIR; silent Direct398_DIR
# spec: MavericksToolchain.cmake -- the -D the error gives is the fix: configured with it the project passes, generates, and lists
#       nothing, and so does a reconfigure after it.
d="$(grep -A2 'configure again with$' "$T/log" | sed -n 's/^ *\(-DCMAKE_PREFIX_PATH=\)"\([^"]*\)"$/\1\2/p')"
[ "$d" = "-DCMAKE_PREFIX_PATH=$T/onpath" ] || fail "the error's -D is '$d', want -DCMAKE_PREFIX_PATH=$T/onpath"
fe cmake "$T/build-fe" "$d" || fail "the configure with the error's -D failed"
grep -q '^-- Generating done' "$T/log" || fail "the configure with the error's -D generated nothing"
[ ! -s "$L" ] || fail "the configure with the error's -D still lists: $(cat "$L")"
fe cmake "$T/build-fe" || fail "the reconfigure after the fix failed"
grep -q '^-- Generating done' "$T/log" || fail "the reconfigure after the fix generated nothing"
[ ! -s "$L" ] || fail "the reconfigure after the fix lists: $(cat "$L")"

# spec: MavericksToolchain.cmake -- a tree first configured by a toolchain without the detector fails once it has one.
mkdir -p "$T/shipyard-pre"
cp -R "$T/shipyard/scripts" "$T/shipyard-pre/"
sed 's/^if(NOT CMAKE_VERSION VERSION_LESS 3.19 AND NOT _mav_in_try AND NOT _mav_deferred)$/if(FALSE)/' \
  "$T/shipyard/MavericksToolchain.cmake" > "$T/shipyard-pre/MavericksToolchain.cmake"
! cmp -s "$T/shipyard/MavericksToolchain.cmake" "$T/shipyard-pre/MavericksToolchain.cmake" \
  || fail "the detector's guard was not found to disable"
printf 'cmake_minimum_required(VERSION 3.24)\nproject(host_paths_pre NONE)\nfind_package(Onpath398 CONFIG REQUIRED)\n' \
  > "$T/pre/CMakeLists.txt"
L="$T/build-pre/mavericks-host-paths.txt"
fe cmake -S "$T/pre" -B "$T/build-pre" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard-pre/MavericksToolchain.cmake" \
  || fail "the configure without the detector failed"
[ ! -e "$L" ] || fail "the toolchain without the detector wrote a list"
cp "$T/shipyard/MavericksToolchain.cmake" "$T/shipyard-pre/MavericksToolchain.cmake"
bad "a tree first configured without the detector" fe cmake "$T/build-pre"
named Onpath398_DIR

# spec: MavericksToolchain.cmake -- -DCMAKE_STAGING_PREFIX and -DCMAKE_SYSTEM_PREFIX_PATH are named prefixes; a relative -D value
#       names nothing, so what it alone names is still reported, also when the build directory reconfigures itself.
cat > "$T/stgp/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.24)
project(host_paths_stg NONE)
set(T "$ENV{TEST_T}")
find_path(STG_H stg398.h PATHS "${T}/stg/include" NO_DEFAULT_PATH)
find_path(SYSP_H sysp398.h PATHS "${T}/sysp/include" NO_DEFAULT_PATH)
find_path(REL_H rel398.h PATHS "${T}/rel/include" NO_DEFAULT_PATH)
CMAKE
L="$T/build-stg/mavericks-host-paths.txt"
bad "the configure naming no prefix" \
  at "$T" fe cmake -S "$T/stgp" -B "$T/build-stg" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake"
named STG_H; named SYSP_H; named REL_H
rm -rf "$T/build-stg"
bad "the configure naming the prefixes" at "$T" fe cmake -S "$T/stgp" -B "$T/build-stg" \
  -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  -DCMAKE_STAGING_PREFIX="$T/stg" -DCMAKE_SYSTEM_PREFIX_PATH="$T/sysp" -DRel398_INC=rel/include
silent STG_H; silent SYSP_H; named REL_H
bad "the reconfigure naming no prefix" at "$T" fe cmake "$T/build-stg"
silent STG_H; silent SYSP_H; named REL_H
rm -rf "$T/build-stg"
bad "the configure with -DSRC=../../.." at "$T" fe cmake -S "$T/stgp" -B "$T/build-stg" \
  -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" -DSRC=../../..
named STG_H
bad "-DSRC=../../.. reconfigured from the build directory" at "$T/build-stg" fe cmake .
named STG_H; named REL_H

# spec: MavericksToolchain.cmake -- a project's old policies change nothing: no cmake_minimum_required, 2.8.12 and 3.2, each configured
#       twice, under every real CMake 3 found (cmake itself, and HOST_PATHS_CMAKES, a space-separated list); CMake 4
#       configures none of them (CMP0000, and no compatibility below 3.5).
pol() {  # CMAKE MINIMUM
  rm -rf "$T/pol" "$T/build-pol"; mkdir -p "$T/pol"
  { [ -z "$2" ] || printf 'cmake_minimum_required(VERSION %s)\n' "$2"
    printf 'project(host_paths_pol NONE)\nfind_package(Onpath398 CONFIG REQUIRED)\n'; } > "$T/pol/CMakeLists.txt"
  L="$T/build-pol/mavericks-host-paths.txt"
  case "$("$1" --version)" in
    *' 3.1'[0-8].*|*' 3.'[0-9].*)
      fe "$1" -S "$T/pol" -B "$T/build-pol" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
        -DDirect398_DIR="$T/direct/lib/cmake/Direct398" || fail "$1 with minimum '${2:-none}' failed"
      fe "$1" "$T/build-pol" || fail "$1 with minimum '${2:-none}' failed to reconfigure"
      [ ! -e "$L" ] || fail "$1 is before 3.19 and ran the detector" ;;
    *)
      bad "$1 with minimum '${2:-none}'" fe "$1" -S "$T/pol" -B "$T/build-pol" \
        -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" -DDirect398_DIR="$T/direct/lib/cmake/Direct398"
      bad "$1 with minimum '${2:-none}' reconfigured" fe "$1" "$T/build-pol"
      named Onpath398_DIR; silent Direct398_DIR ;;
  esac
  echo "host-paths: $("$1" --version | sed -n 1p) with minimum '${2:-none}': configured twice"
}
cm3=""
for c in cmake ${HOST_PATHS_CMAKES:-}; do
  case "$("$c" --version 2>/dev/null | sed -n 1p)" in *' 3.'*) cm3="$cm3 $c" ;; esac
done
if [ -z "$cm3" ]; then
  echo "host-paths: SKIPPED the old-policy configures: no CMake 3 (cmake, or HOST_PATHS_CMAKES)"
fi
for c in $cm3; do
  for m in "" 2.8.12 3.2; do pol "$c" "$m"; done
done
echo "host-paths: host header '$host_h', library '$host_l', framework '$host_f'"
echo "PASS: toolchain-host-paths"
