#!/bin/sh
# platform: host-agnostic
# spec: MavericksToolchain.cmake -- find_path, find_library and find_package never search the build host's own
#       prefixes, include, library or framework directories, CMake's own prefix among them, nor a prefix PATH
#       implies (shipyard QUEUE 398); the pinned SDK and a product's CMAKE_PREFIX_PATH are searched as before.
set -eu
command -v cmake >/dev/null 2>&1 || { echo 'SKIP: toolchain-host-prefixes needs cmake'; exit 77; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_tmp="${TMPDIR:-/tmp}"
T="$(mktemp -d "${_tmp%/}/host-prefixes.XXXXXX")"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/shipyard/scripts" "$T/shipyard/components/clang22" "$T/llvm/bin" "$T/project" \
         "$T/SDK/usr/include" "$T/SDK/usr/lib" "$T/mine/include" "$T/mine/lib" \
         "$T/onpath/bin" "$T/onpath/lib/cmake/Onpath398" "$T/mine/bin" "$T/mine/lib/cmake/Mine398"
cp "$ROOT/MavericksToolchain.cmake" "$T/shipyard/"
printf '#!/bin/sh\nprintf "%%s\\n" "$TEST_SDK"\n' > "$T/shipyard/scripts/fetch_sdk.sh"
printf '#!/bin/sh\nprintf "%%s\\n" "$TEST_LLVM"\n' > "$T/shipyard/scripts/fetch_clang22.sh"
for t in clang clang++ ld64.lld; do printf '#!/bin/sh\n' > "$T/llvm/bin/$t"; chmod 755 "$T/llvm/bin/$t"; done
: > "$T/SDK/usr/include/sdkonly398.h"; : > "$T/SDK/usr/lib/libsdkonly398.tbd"
: > "$T/mine/include/mine398.h"; : > "$T/mine/lib/libmine398.a"
: > "$T/onpath/lib/cmake/Onpath398/Onpath398Config.cmake"; : > "$T/mine/lib/cmake/Mine398/Mine398Config.cmake"
export TEST_SDK="$T/SDK" TEST_LLVM="$T/llvm"

# platform: the build host's own prefixes are not ours to write, so the host side of the proof is a header and a
#           library the host really has there (fuse.h and libfuse.dylib on a Mac with macFUSE, zstd.h on Linux),
#           when it has any; the stand-ins above prove the SDK and CMAKE_PREFIX_PATH are still searched. CMake's
#           own prefix is among them (pkgsrc's CMake searches /opt/pkg/include and /opt/pkg/lib), and so is the
#           first framework in /Library/Frameworks (macFUSE's, on a Mac that has it).
cmake_prefix="$(printf 'get_filename_component(p "${CMAKE_ROOT}/../.." ABSOLUTE)\nmessage("${p}")\n' > "$T/root.cmake"
                cmake -P "$T/root.cmake" 2>&1)"
host_h=""; host_l=""; host_f=""
for f in /Library/Frameworks/*.framework; do
  [ -d "$f" ] && { host_f="$(basename "$f" .framework)"; break; }
done
for p in "$cmake_prefix" /usr/local /usr /opt/homebrew /opt/local; do
  if [ -z "$host_h" ] && [ -d "$p/include" ]; then
    for f in "$p"/include/*.h; do
      [ -f "$f" ] && [ ! -e "$T/SDK/usr/include/${f##*/}" ] && { host_h="${f##*/}"; break; }
    done
  fi
  if [ -z "$host_l" ] && [ -d "$p/lib" ]; then
    for f in "$p"/lib/lib*.a "$p"/lib/lib*.dylib; do
      n="${f##*/lib}"; n="${n%.*}"
      # platform: find_library names libfoo.2.dylib foo, never foo.2, so a dotted name proves nothing
      case "$n" in *.*|'') continue ;; esac
      [ -f "$f" ] && { host_l="$n"; break; }
    done
  fi
done
export HOST_H="$host_h" HOST_L="$host_l" HOST_F="$host_f"

cat > "$T/project/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.23)
project(host_prefixes NONE)
find_path(SDK_H sdkonly398.h)
find_library(SDK_L sdkonly398)
find_path(MINE_H mine398.h)
find_library(MINE_L mine398)
if(NOT SDK_H STREQUAL "$ENV{TEST_SDK}/usr/include")
  message(FATAL_ERROR "the SDK's header was not found in the SDK: ${SDK_H}")
endif()
if(NOT SDK_L STREQUAL "$ENV{TEST_SDK}/usr/lib/libsdkonly398.tbd")
  message(FATAL_ERROR "the SDK's library was not found in the SDK: ${SDK_L}")
endif()
if(NOT MINE_H STREQUAL "$ENV{TEST_MINE}/include" OR NOT MINE_L STREQUAL "$ENV{TEST_MINE}/lib/libmine398.a")
  message(FATAL_ERROR "CMAKE_PREFIX_PATH is no longer searched: ${MINE_H} ${MINE_L}")
endif()
if(NOT "$ENV{HOST_H}" STREQUAL "")
  find_path(HOST_H_DIR "$ENV{HOST_H}")
  if(HOST_H_DIR)
    message(FATAL_ERROR "find_path reached the build host's own $ENV{HOST_H} in ${HOST_H_DIR}")
  endif()
endif()
if(NOT "$ENV{HOST_L}" STREQUAL "")
  find_library(HOST_L_PATH "$ENV{HOST_L}")
  if(HOST_L_PATH)
    message(FATAL_ERROR "find_library reached the build host's own $ENV{HOST_L}: ${HOST_L_PATH}")
  endif()
endif()
if(NOT "$ENV{HOST_F}" STREQUAL "")
  find_library(HOST_F_PATH "$ENV{HOST_F}")
  if(HOST_F_PATH)
    message(FATAL_ERROR "find_library reached the build host's own $ENV{HOST_F}.framework: ${HOST_F_PATH}")
  endif()
endif()
# platform: mine/bin is on PATH too, and a prefix the caller names stays searched
find_package(Mine398 CONFIG QUIET)
if(NOT Mine398_DIR STREQUAL "$ENV{TEST_MINE}/lib/cmake/Mine398")
  message(FATAL_ERROR "find_package no longer reaches CMAKE_PREFIX_PATH when its bin is on PATH: ${Mine398_DIR}")
endif()
find_package(Onpath398 CONFIG QUIET)
if(Onpath398_FOUND)
  message(FATAL_ERROR "find_package reached ${Onpath398_DIR} through a bin directory on PATH")
endif()
if(NOT "$ENV{PKG_CONFIG_LIBDIR}" STREQUAL "$ENV{TEST_SDK}/usr/lib/pkgconfig")
  message(FATAL_ERROR "pkg-config still reads the build host's own .pc files: PKG_CONFIG_LIBDIR='$ENV{PKG_CONFIG_LIBDIR}'")
endif()
foreach(p IN LISTS CMAKE_SYSTEM_PREFIX_PATH)
  if(NOT p MATCHES "^$ENV{TEST_SDK}/" AND NOT p IN_LIST CMAKE_SYSTEM_IGNORE_PREFIX_PATH)
    message(FATAL_ERROR "the system prefix ${p} is searched; MavericksToolchain.cmake must ignore it")
  endif()
endforeach()
foreach(d IN LISTS CMAKE_SYSTEM_INCLUDE_PATH CMAKE_SYSTEM_LIBRARY_PATH CMAKE_SYSTEM_FRAMEWORK_PATH)
  if(NOT d MATCHES "^$ENV{TEST_SDK}/" AND NOT d IN_LIST CMAKE_SYSTEM_IGNORE_PATH)
    message(FATAL_ERROR "the system directory ${d} is searched; MavericksToolchain.cmake must ignore it")
  endif()
endforeach()
message(STATUS "host-prefixes: host header '$ENV{HOST_H}', library '$ENV{HOST_L}', framework '$ENV{HOST_F}'")
CMAKE
export TEST_MINE="$T/mine"
unset PKG_CONFIG_LIBDIR
if PATH="$T/onpath/bin:$T/mine/bin:$PATH" cmake -S "$T/project" -B "$T/build" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
     -DCMAKE_PREFIX_PATH="$T/mine" > "$T/log" 2>&1; then
  grep 'host-prefixes:' "$T/log" | sed 's/^-- //'
  [ -n "$host_h$host_l$host_f" ] || echo "note: this host has no header, library or framework of its own to try"
  echo "PASS: toolchain-host-prefixes"
else
  cat "$T/log"; echo "FAIL: toolchain-host-prefixes"; exit 1
fi
