#!/bin/sh
# platform: host-agnostic
#   usage: linux-arm64-link-test.sh
#          Linux arm64 configure links Mach-O arm64: a one-file C project, configured through
#          MavericksToolchain.cmake with the pinned clang22's Linux archive (components/clang22) and the
#          pinned 11.3 SDK without caller compiler or linker overrides, is arm64 Mach-O at minos 11.0.
set -eu
[ "$(uname -s)" = Linux ] || { echo 'SKIP: Linux arm64 cross-link'; exit 77; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/linux-arm64.XXXXXX")"; trap 'rm -rf "$T"' EXIT
LLVM="$(sh "$ROOT/scripts/fetch_clang22.sh" "$ROOT/components/clang22")"
SDK="$(sh "$ROOT/scripts/fetch_sdk.sh" --arch arm64)"
mkdir -p "$T/project"
cat > "$T/project/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(arm64_link C)
if(NOT CMAKE_C_COMPILER STREQUAL "${EXPECTED_LLVM}/bin/clang" OR
   NOT CMAKE_C_COMPILER_TARGET STREQUAL "arm64-apple-macos11.0" OR
   NOT CMAKE_OSX_SYSROOT STREQUAL "${EXPECTED_SDK}" OR
   NOT CMAKE_OSX_DEPLOYMENT_TARGET STREQUAL "11.0")
  message(FATAL_ERROR "Linux arm64 configure did not select the pinned compiler, SDK and deployment target")
endif()
string(FIND "${CMAKE_EXE_LINKER_FLAGS}" "--ld-path=${EXPECTED_LLVM}/bin/ld64.lld" linker_position)
if(linker_position LESS 0)
  message(FATAL_ERROR "Linux arm64 configure did not select the pinned linker")
endif()
add_executable(hello hello.c)
CMAKE
printf 'int main(void) { return 0; }\n' > "$T/project/hello.c"
(
  unset C CC CFLAGS LDFLAGS SDKROOT MACOSX_DEPLOYMENT_TARGET &&
  cmake -S "$T/project" -B "$T/build" \
    -DCMAKE_TOOLCHAIN_FILE="$ROOT/MavericksToolchain.cmake" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DEXPECTED_LLVM="$LLVM" -DEXPECTED_SDK="$SDK"
) || exit 1
cmake --build "$T/build"
archs="$("$LLVM/bin/llvm-lipo" -info "$T/build/hello" | sed -n 's/.*: //p' | sed 's/[[:space:]]*$//')"
[ "$archs" = arm64 ] || { echo "FAIL: Linux arm64 configure must link a Mach-O of arch arm64 (the toolchain file kept x86_64?), got '$archs'"; exit 1; }
slices="$(LIPO="$LLVM/bin/llvm-lipo" OTOOL="$LLVM/bin/llvm-otool" sh "$ROOT/scripts/macho-slices.sh" "$T/build/hello")"
[ "$slices" = 'arm64 EXECUTE 11.0 11.3' ] \
  || { echo "FAIL: the arm64 slice must record minos 11.0 and sdk 11.3 (deployment target and SDK pinned per arch), got '$slices'"; "$LLVM/bin/llvm-otool" -l "$T/build/hello" | grep -A4 -e LC_BUILD_VERSION -e LC_VERSION_MIN; exit 1; }
echo 'PASS: linux-arm64-link configures and links Mach-O arm64, minos 11.0, sdk 11.3'
