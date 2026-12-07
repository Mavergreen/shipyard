#!/bin/sh
# platform: host-agnostic
set -eu
[ "$(uname -s)" = Linux ] || { echo 'SKIP: Linux CMake host configuration'; exit 77; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/linux-host.XXXXXX")"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/shipyard/scripts" "$T/project" "$T/SDK with spaces"
cp "$ROOT/MavericksToolchain.cmake" "$T/shipyard/"
cat > "$T/shipyard/scripts/fetch_sdk.sh" <<'SH'
#!/bin/sh
printf '%s\n' "$TEST_SDK"
SH
cat > "$T/shipyard/scripts/fetch_clang22.sh" <<'SH'
#!/bin/sh
[ "${1##*/}" = clang22 ] && [ -d "$1" ] || { echo "fetch_clang22 stub: not a components/clang22: $1" >&2; exit 2; }
printf '%s\n' "$TEST_LLVM"
SH
mkdir -p "$T/shipyard/components/clang22" "$T/llvm/bin"
for t in clang clang++ ld64.lld llvm-install-name-tool llvm-ar llvm-ranlib llvm-strip llvm-nm; do
  printf '#!/bin/sh\n' > "$T/llvm/bin/$t"; chmod 755 "$T/llvm/bin/$t"
done
export TEST_LLVM="$T/llvm"
cat > "$T/project/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(host_contract NONE)
if(NOT CMAKE_SYSTEM_NAME STREQUAL "Darwin" OR NOT CMAKE_SYSTEM_PROCESSOR STREQUAL "$ENV{TEST_ARCH}")
  message(FATAL_ERROR "Linux configure did not select Darwin/$ENV{TEST_ARCH}")
endif()
if(NOT CMAKE_CROSSCOMPILING)
  message(FATAL_ERROR "must not execute target probes as Linux programs")
endif()
if(NOT CMAKE_OSX_DEPLOYMENT_TARGET STREQUAL "$ENV{TEST_FLOOR}")
  message(FATAL_ERROR "incorrect floor")
endif()
foreach(lang C OBJC CXX OBJCXX)
  set(want "$ENV{TEST_LLVM}/bin/clang")
  if(lang MATCHES "XX$")
    set(want "${want}++")
  endif()
  if(lang STREQUAL "C" AND DEFINED ENV{TEST_C})
    set(want "$ENV{TEST_C}")
  elseif(NOT CMAKE_${lang}_COMPILER_TARGET STREQUAL "$ENV{TEST_ARCH}-apple-macos$ENV{TEST_FLOOR}")
    message(FATAL_ERROR "${lang} targets '${CMAKE_${lang}_COMPILER_TARGET}', not the arch's floor")
  endif()
  if(NOT CMAKE_${lang}_COMPILER STREQUAL want)
    message(FATAL_ERROR "${lang} compiler is '${CMAKE_${lang}_COMPILER}', not ${want}")
  endif()
endforeach()
if(NOT MAVERICKS_CLANG22 STREQUAL "$ENV{TEST_LLVM}")
  message(FATAL_ERROR "MAVERICKS_CLANG22 is '${MAVERICKS_CLANG22}', so include(Mavericks) would refuse the clang22 it chose")
endif()
if("$ENV{TEST_ARCH}" STREQUAL "arm64")
  if(NOT CMAKE_EXE_LINKER_FLAGS_INIT STREQUAL "-fuse-ld=lld --ld-path=$ENV{TEST_LLVM}/bin/ld64.lld")
    message(FATAL_ERROR "links with '${CMAKE_EXE_LINKER_FLAGS_INIT}', not clang22's ld64.lld")
  endif()
  foreach(lang C OBJC)
    if(NOT CMAKE_${lang}_FLAGS_INIT STREQUAL "--no-default-config")
      message(FATAL_ERROR "arm64 ${lang} flags are '${CMAKE_${lang}_FLAGS_INIT}': clang.cfg's libc++.a is x86_64 only")
    endif()
  endforeach()
  foreach(lang CXX OBJCXX)
    if(NOT CMAKE_${lang}_FLAGS_INIT STREQUAL "--no-default-config -nostdinc++ -isystem \"$ENV{TEST_SDK}/usr/include/c++/v1\"")
      message(FATAL_ERROR "arm64 ${lang} flags are '${CMAKE_${lang}_FLAGS_INIT}', not the SDK's own libc++ headers, quoted")
    endif()
  endforeach()
elseif(DEFINED ENV{TEST_NO_RECAULK})
  if(NOT CMAKE_C_FLAGS_INIT STREQUAL "--no-default-config" OR NOT CMAKE_ASM_FLAGS_INIT STREQUAL "--no-default-config"
     OR NOT CMAKE_ASM_COMPILER_TARGET STREQUAL "x86_64-apple-macos$ENV{TEST_FLOOR}")
    message(FATAL_ERROR "MAVERICKS_NO_RECAULK: C '${CMAKE_C_FLAGS_INIT}', ASM '${CMAKE_ASM_FLAGS_INIT}' "
      "targeting '${CMAKE_ASM_COMPILER_TARGET}': C and assembly must skip clang.cfg and keep the floor")
  endif()
  if(CMAKE_CXX_FLAGS_INIT OR CMAKE_OBJC_FLAGS_INIT OR CMAKE_OBJCXX_FLAGS_INIT OR CMAKE_EXE_LINKER_FLAGS_INIT)
    message(FATAL_ERROR "MAVERICKS_NO_RECAULK reached C++ or Objective-C, which keep clang.cfg")
  endif()
elseif(DEFINED ENV{TEST_NO_CPU_DISPATCH})
  foreach(lang C CXX OBJC OBJCXX)
    if(NOT CMAKE_${lang}_FLAGS_INIT STREQUAL "-DRECAULK_NO_CPU_DISPATCH")
      message(FATAL_ERROR "MAVERICKS_RECAULK_NO_CPU_DISPATCH: ${lang} flags are '${CMAKE_${lang}_FLAGS_INIT}', "
        "not -DRECAULK_NO_CPU_DISPATCH alone: every language that can include math.h defines it and keeps clang.cfg")
    endif()
  endforeach()
  if(CMAKE_ASM_FLAGS_INIT OR CMAKE_EXE_LINKER_FLAGS_INIT)
    message(FATAL_ERROR "MAVERICKS_RECAULK_NO_CPU_DISPATCH reached assembly or the link, which keep clang.cfg as they are")
  endif()
elseif(CMAKE_EXE_LINKER_FLAGS_INIT OR CMAKE_CXX_FLAGS_INIT OR CMAKE_C_FLAGS_INIT OR CMAKE_ASM_FLAGS_INIT)
  message(FATAL_ERROR "x86_64 links with '${CMAKE_EXE_LINKER_FLAGS_INIT}' and compiles with "
    "'${CMAKE_C_FLAGS_INIT}' '${CMAKE_CXX_FLAGS_INIT}', overriding clang22's own config as 10.9 does not")
endif()
get_filename_component(actual_sdk "${CMAKE_OSX_SYSROOT}" REALPATH)
get_filename_component(expected_sdk "$ENV{TEST_SDK}" REALPATH)
if(NOT actual_sdk STREQUAL expected_sdk)
  message(FATAL_ERROR "SDK path lost: ${CMAKE_OSX_SYSROOT} (expected $ENV{TEST_SDK})")
endif()
CMAKE
export TEST_SDK="$T/SDK with spaces"
TEST_ARCH=x86_64 TEST_FLOOR=10.9 cmake -S "$T/project" -B "$T/build" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake"
TEST_NO_RECAULK=1 TEST_ARCH=x86_64 TEST_FLOOR=10.9 cmake -S "$T/project" -B "$T/norecaulk" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" -DMAVERICKS_NO_RECAULK=ON
TEST_NO_CPU_DISPATCH=1 TEST_ARCH=x86_64 TEST_FLOOR=10.9 cmake -S "$T/project" -B "$T/nodispatch" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" -DMAVERICKS_RECAULK_NO_CPU_DISPATCH=ON
if TEST_ARCH=x86_64 TEST_FLOOR=10.9 cmake -S "$T/project" -B "$T/both" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
     -DMAVERICKS_NO_RECAULK=ON -DMAVERICKS_RECAULK_NO_CPU_DISPATCH=ON > "$T/both.log" 2>&1; then
  echo "FAIL: MAVERICKS_NO_RECAULK with MAVERICKS_RECAULK_NO_CPU_DISPATCH configured" >&2; exit 1
fi
grep -q 'MAVERICKS_NO_RECAULK leaves Recaulk out' "$T/both.log" || { cat "$T/both.log" >&2; echo "FAIL: the conflict did not name both knobs" >&2; exit 1; }
TEST_ARCH=arm64 TEST_FLOOR=11.0 cmake -S "$T/project" -B "$T/arm" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" -DCMAKE_OSX_ARCHITECTURES=arm64
TEST_C=/bin/true TEST_ARCH=x86_64 TEST_FLOOR=10.9 cmake -S "$T/project" -B "$T/named" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" -DCMAKE_C_COMPILER=/bin/true
mkdir -p "$T/tools"
cat > "$T/tools/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(host_tools NONE)
foreach(pair INSTALL_NAME_TOOL=llvm-install-name-tool AR=llvm-ar RANLIB=llvm-ranlib STRIP=llvm-strip NM=llvm-nm)
  string(REPLACE "=" ";" pair "${pair}")
  list(GET pair 0 var)
  list(GET pair 1 tool)
  get_filename_component(have "${CMAKE_${var}}" REALPATH)
  get_filename_component(want "$ENV{TEST_LLVM}/bin/${tool}" REALPATH)
  if(NOT have STREQUAL want)
    message(FATAL_ERROR "CMAKE_${var} is '${CMAKE_${var}}', not the compiler's own ${tool}: a Linux host has no "
      "install_name_tool, and its ar, ranlib, strip and nm are binutils', which do not write Mach-O")
  endif()
endforeach()
CMAKE
TEST_LLVM="$T/llvm" cmake -S "$T/tools" -B "$T/tools-build" -DCMAKE_TOOLCHAIN_FILE="$T/shipyard/MavericksToolchain.cmake" \
  -DCMAKE_OBJC_COMPILER="$T/llvm/bin/clang"
echo "PASS: Linux cross configuration selects the arch, its floor, the pinned SDK path, clang22 for every unnamed compiler and its Mach-O tools, and each Recaulk knob"
