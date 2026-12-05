#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/updater.cmake -- check exact target flags and refusals using the native CMake policy on either host.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/updater-compiler-policy.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat > "$w/check.cmake" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
include("${POLICY}")
function(target_compile_options target visibility)
  foreach(flag IN LISTS ARGN)
    file(APPEND "${FLAGS_FILE}" "compile ${flag}\n")
  endforeach()
endfunction()
function(target_link_options target visibility)
  foreach(flag IN LISTS ARGN)
    file(APPEND "${FLAGS_FILE}" "link ${flag}\n")
  endforeach()
endfunction()
shipyard_updater_compiler_flags(fixture)
CMAKE
run() {
  wanted=$1
  shift
  rc=0
  cmake -DPOLICY="$here/scripts/policy/updater.cmake" -DFLAGS_FILE="$w/flags" "$@" -P "$w/check.cmake" > "$w/log" 2>&1 || rc=$?
  [ "$rc" -eq "$wanted" ] || { cat "$w/log"; exit 1; }
}
run 0 -DCMAKE_OBJC_COMPILER_ID=Clang -DCMAKE_OBJC_COMPILER_VERSION=22.1.1 \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0
cat > "$w/expected" <<'FLAGS'
compile -fobjc-arc
compile --no-default-config
link --no-default-config
link -fuse-ld=lld
compile --target=arm64-apple-macos11.0
link --target=arm64-apple-macos11.0
FLAGS
cmp "$w/expected" "$w/flags"
run 1 -DCMAKE_OBJC_COMPILER_ID=Clang -DCMAKE_OBJC_COMPILER_VERSION=21.1.1
grep -q 'the updater builds with clang22' "$w/log"
run 1 -DCMAKE_OBJC_COMPILER_ID=Clang -DCMAKE_OBJC_COMPILER_VERSION=22.1.1 \
  -DCMAKE_OSX_ARCHITECTURES=x86_64 -DCMAKE_OSX_DEPLOYMENT_TARGET=10.9 \
  -DCMAKE_OBJC_COMPILER_TARGET=x86_64-apple-macos10.10
grep -q 'CMAKE_OBJC_COMPILER_TARGET is' "$w/log"
run 1 -DCMAKE_OBJC_COMPILER_ID=GNU
grep -q 'unsupported Objective-C compiler' "$w/log"
run 0 -DCMAKE_OBJC_COMPILER_ID=AppleClang
grep -q 'built with AppleClang' "$w/log"
printf 'PASS: updater-compiler-policy\n'
