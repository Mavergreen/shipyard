#!/bin/sh
# platform: host-agnostic
#   usage: umbrella-langs-portable-test.sh [mavericks-shipyard source dir]
#          include(Mavericks) is includable for every language set once the AppleClang gate is turned
#          off, and leaves a caller's CMAKE_OSX_* alone. The gate's own cases are umbrella-langs.sh's.
set -eu
SC="${CMAKE:-$(command -v shipyard-cmake || echo cmake)}"
command -v "$SC" >/dev/null 2>&1 || { echo "SKIP: no cmake"; exit 77; }
SRC="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
T=$(mktemp -d "${TMPDIR:-/tmp}/umbrella-portable.XXXXXX"); trap 'rm -rf "$T"' EXIT
# platform: a trailing TMPDIR slash can produce doubled separators, which CMake normalizes in FILEPATH cache entries.
T=$(CDPATH='' cd "$T" && pwd -P)
CL="$(sh "$SRC/scripts/fetch_clang22.sh" "$SRC/components/clang22")"
CC="$CL/bin/clang"
CCARGS="-DCMAKE_C_COMPILER=$CC -DCMAKE_OBJC_COMPILER=$CC -DCMAKE_C_FLAGS=--no-default-config -DCMAKE_OBJC_FLAGS=--no-default-config -DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=lld"

cfg() {  # $1=langs
  d="$T/p"; b="$T/build"; rm -rf "$d" "$b"; mkdir -p "$d"
  cat > "$d/CMakeLists.txt" <<CM
cmake_minimum_required(VERSION 3.16)
project(u LANGUAGES $1)
list(APPEND CMAKE_MODULE_PATH "$SRC")
set(MAVERICKS_REQUIRE_APPLECLANG OFF)
include(Mavericks)
CM
  "$SC" -S "$d" -B "$b" $CCARGS -DCMAKE_C_COMPILER_TARGET=x86_64-apple-macos10.9 -DCMAKE_OBJC_COMPILER_TARGET=x86_64-apple-macos10.9 \
    -DCMAKE_TOOLCHAIN_FILE="$SRC/MavericksToolchain.cmake" >"$T/log" 2>&1 \
    || { echo "FAIL: include(Mavericks) must configure for LANGUAGES $1:"; tail -20 "$T/log"; exit 1; }
}

cfg NONE
cfg C
cfg OBJC
cfg "C OBJC"

# spec: MavericksToolchain.cmake -- select the explicitly pinned compiler's own Mach-O companion tools on the native host and preserve a caller's tool override.
d="$T/tool-project"
mkdir -p "$d"
cat > "$d/CMakeLists.txt" <<'CM'
cmake_minimum_required(VERSION 3.16)
project(pinned_tools LANGUAGES C)
add_library(dependency SHARED dependency.c)
add_library(client SHARED client.c)
target_link_libraries(client PRIVATE dependency)
set_target_properties(client PROPERTIES INSTALL_RPATH "@loader_path")
install(TARGETS dependency client LIBRARY DESTINATION lib)
CM
printf 'void dependency(void) {}\n' > "$d/dependency.c"
printf 'void dependency(void); void client(void) { dependency(); }\n' > "$d/client.c"
sdk=$(sh "$SRC/scripts/fetch_sdk.sh" --arch x86_64)
configure_tools() {
  build=$1;shift
  "$SC" -S "$d" -B "$build" $CCARGS -DCMAKE_C_COMPILER_TARGET=x86_64-apple-macos10.9 \
    -DCMAKE_TOOLCHAIN_FILE="$SRC/MavericksToolchain.cmake" "$@" > "$T/tools.log" 2>&1 ||
    { cat "$T/tools.log"; exit 1; }
  grep -Fxq "CMAKE_OSX_SYSROOT:PATH=$sdk" "$build/CMakeCache.txt" ||
    { echo 'FAIL: selecting companion tools must preserve the pinned SDK'; exit 1; }
}
configure_tools "$T/tools-build"
grep -Fxq "CMAKE_INSTALL_NAME_TOOL:FILEPATH=$CL/bin/llvm-install-name-tool" "$T/tools-build/CMakeCache.txt" ||
  { echo 'FAIL: the pinned Clang must select its Mach-O install_name_tool'; exit 1; }
"$SC" --build "$T/tools-build" > "$T/tools-build.log" 2>&1 &&
  "$SC" --install "$T/tools-build" --prefix "$T/tools-installed" >> "$T/tools-build.log" 2>&1 ||
  { cat "$T/tools-build.log"; exit 1; }
# platform: Linux CMake 3.28 omits LC_RPATH for this cross-build fixture; the native install exercises the rpath rewrite.
if [ "$(uname -s)" = Darwin ];then
  "$CL/bin/llvm-otool" -l "$T/tools-installed/lib/libclient.dylib" > "$T/client-loads"
  awk '$1=="cmd" {rpath=$2=="LC_RPATH"} rpath && $1=="path" && $2=="@loader_path" {ok++} END{exit ok!=1}' "$T/client-loads" ||
    { cat "$T/client-loads"; echo 'FAIL: the installed Mach-O must carry the requested loader-relative rpath'; exit 1; }
fi
ln -s "$CL/bin/llvm-install-name-tool" "$T/override-tool"
configure_tools "$T/tools-override" "-DCMAKE_INSTALL_NAME_TOOL:FILEPATH=$T/override-tool"
grep -Fxq "CMAKE_INSTALL_NAME_TOOL:FILEPATH=$T/override-tool" "$T/tools-override/CMakeCache.txt" ||
  { echo 'FAIL: the explicitly selected install_name_tool must be retained'; exit 1; }

# platform: without a toolchain file a Linux host configures for Linux and ignores CMAKE_OSX_*, so the
#           try_compile links with no sysroot; naming Darwin applies the caller's own CMAKE_OSX_SYSROOT.
sysname=""; [ "$(uname -s)" != Linux ] || sysname=-DCMAKE_SYSTEM_NAME=Darwin
if "$CL/bin/clang" -print-targets | grep -q aarch64; then
  d="$T/marr"; mkdir -p "$d"
  cat > "$d/CMakeLists.txt" <<CM
cmake_minimum_required(VERSION 3.16)
project(u LANGUAGES C)
list(APPEND CMAKE_MODULE_PATH "$SRC")
set(MAVERICKS_REQUIRE_APPLECLANG OFF)
include(Mavericks)
if(NOT CMAKE_OSX_ARCHITECTURES STREQUAL "arm64" OR NOT CMAKE_OSX_DEPLOYMENT_TARGET STREQUAL "12.0")
  message(FATAL_ERROR "umbrella changed arch/target to [\${CMAKE_OSX_ARCHITECTURES}]/[\${CMAKE_OSX_DEPLOYMENT_TARGET}]")
endif()
CM
  "$SC" -S "$d" -B "$T/build-arm" $sysname $CCARGS -DCMAKE_C_COMPILER_TARGET=arm64-apple-macos12.0 -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 \
    -DCMAKE_OSX_SYSROOT="$(sh "$SRC/scripts/fetch_sdk.sh" --arch arm64)" >"$T/log" 2>&1 \
    || { echo "FAIL: include(Mavericks) must not touch a project's CMAKE_OSX_*:"; tail -20 "$T/log"; exit 1; }
fi

echo "PASS: umbrella-langs-portable"
