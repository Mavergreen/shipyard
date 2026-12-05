# MavericksToolchain.cmake -- a CMake toolchain file: the family's PINNED SDK, arch and deployment target,
# set BEFORE project() so compiler detection and find_library see the pinned SDK (a sysroot set later
# misses both -- the SDK-pinning spike's porthole could not find Cocoa that way). One arch per configure:
#   x86_64 (default) -> MacOSX10.9.sdk, deployment target 10.9
#   arm64            -> MacOSX11.3.sdk, deployment target 11.0
# On a 10.9 host (x86_64 only) the sysroot is the same fetched pin: the build never asks
# xcrun, so it is identical with or without the Command Line Tools (vision area 18 A). Package-time
# conformance verifies what each build records. Pins: scripts/sdk-pins.sh; rule: SKILL.md "SDK pinning".
# Use it via the shipyard presets (mavericks-x86_64 / macos-arm64) or -DCMAKE_TOOLCHAIN_FILE=<this>.
# spec: tests/mavericks-presets-test.sh -- the presets' binaryDir is under MAVERICKS_BUILD_ROOT, and
#       an empty one would put the build at /.
if(DEFINED MAVERICKS_PRESET_BUILD_ROOT)
  include("${CMAKE_CURRENT_LIST_DIR}/scripts/policy/cmake-preset-root.cmake")
endif()
# spec: tests/mavericks-presets-test.sh -- reject source-local build paths before fetching the SDK.
get_property(_mav_try_compile GLOBAL PROPERTY IN_TRY_COMPILE)
if(NOT _mav_try_compile)
  execute_process(
    COMMAND sh "${CMAKE_CURRENT_LIST_DIR}/scripts/policy/check-build-directory.sh"
      "${CMAKE_SOURCE_DIR}" "${CMAKE_BINARY_DIR}"
    RESULT_VARIABLE _mav_build_boundary)
  if(_mav_build_boundary STREQUAL "1")
    message(FATAL_ERROR "MavericksToolchain.cmake: build directory must be outside the source checkout: ${CMAKE_BINARY_DIR}")
  elseif(NOT _mav_build_boundary STREQUAL "0")
    message(FATAL_ERROR "MavericksToolchain.cmake: could not verify the source and build directory boundary")
  endif()
endif()
if(NOT CMAKE_OSX_ARCHITECTURES)
  set(CMAKE_OSX_ARCHITECTURES x86_64 CACHE STRING "one arch per configure" FORCE)
endif()
list(LENGTH CMAKE_OSX_ARCHITECTURES _mav_n)
if(NOT _mav_n EQUAL 1)
  message(FATAL_ERROR "MavericksToolchain.cmake: one arch per configure (got '${CMAKE_OSX_ARCHITECTURES}') -- "
                      "each arch pins a different SDK; build each and merge with lipo-merge-tree.sh")
endif()
if(CMAKE_OSX_ARCHITECTURES STREQUAL "x86_64")
  set(_mav_target 10.9)
elseif(CMAKE_OSX_ARCHITECTURES STREQUAL "arm64")
  set(_mav_target 11.0)
else()
  message(FATAL_ERROR "MavericksToolchain.cmake: arch '${CMAKE_OSX_ARCHITECTURES}' has no pinned SDK (x86_64 and arm64 do)")
endif()
execute_process(COMMAND sw_vers -productVersion OUTPUT_VARIABLE _mav_osv
                OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
if(_mav_osv MATCHES "^10\\.9\\.")
  if(NOT CMAKE_OSX_ARCHITECTURES STREQUAL "x86_64")
    message(FATAL_ERROR "MavericksToolchain.cmake: a 10.9 host builds x86_64 only (got '${CMAKE_OSX_ARCHITECTURES}'): "
                        "build arm64 on a modern Mac or on Linux")
  endif()
endif()
execute_process(
  COMMAND sh "${CMAKE_CURRENT_LIST_DIR}/scripts/fetch_sdk.sh" --arch "${CMAKE_OSX_ARCHITECTURES}"
  OUTPUT_VARIABLE _mav_sdk OUTPUT_STRIP_TRAILING_WHITESPACE RESULT_VARIABLE _mav_rc)
if(NOT _mav_rc EQUAL 0)
  message(FATAL_ERROR "MavericksToolchain.cmake: fetch_sdk.sh --arch ${CMAKE_OSX_ARCHITECTURES} failed")
endif()
set(CMAKE_OSX_SYSROOT "${_mav_sdk}" CACHE PATH "the pinned SDK" FORCE)
if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux")
  set(CMAKE_SYSTEM_NAME Darwin)
  set(CMAKE_SYSTEM_PROCESSOR "${CMAKE_OSX_ARCHITECTURES}")
  set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
  # spec: tests/linux-toolchain-test.sh -- a language with no compiler named (-D or its environment
  #       variable) gets the pinned clang22, targeting the arch's floor and linking with its ld64.lld,
  #       so a Linux build needs nothing beyond the preset.
  # spec: tests/linux-cxx-own-libcxx-test.sh -- x86_64 keeps clang22's own clang.cfg and clang++.cfg,
  #       so it links as clang22 on 10.9 does: Recaulk, the toolchain's libc++ and the cfg's linker.
  # spec: tests/linux-arm64-sdk-libcxx-test.sh -- arm64 C++ compiles against the SDK's libc++ headers.
  # platform: arm64 skips them and uses the SDK's own libc++, headers and dylib together.
  set(_mav_cl "")
  foreach(_mav_lang C CXX OBJC OBJCXX)
    if(DEFINED CMAKE_${_mav_lang}_COMPILER OR DEFINED ENV{${_mav_lang}})
      continue()
    endif()
    if(_mav_lang STREQUAL "C" AND DEFINED ENV{CC})
      continue()
    endif()
    if(NOT _mav_cl)
      execute_process(
        COMMAND sh "${CMAKE_CURRENT_LIST_DIR}/scripts/fetch_clang22.sh" "${CMAKE_CURRENT_LIST_DIR}/components/clang22"
        OUTPUT_VARIABLE _mav_cl OUTPUT_STRIP_TRAILING_WHITESPACE RESULT_VARIABLE _mav_rc)
      if(NOT _mav_rc EQUAL 0 OR NOT EXISTS "${_mav_cl}/bin/clang")
        message(FATAL_ERROR "MavericksToolchain.cmake: fetch_clang22.sh could not provide the pinned clang22")
      endif()
      set(MAVERICKS_CLANG22 "${_mav_cl}")
      if(CMAKE_OSX_ARCHITECTURES STREQUAL "arm64")
        foreach(_mav_kind EXE SHARED MODULE)
          set(CMAKE_${_mav_kind}_LINKER_FLAGS_INIT "-fuse-ld=lld --ld-path=${_mav_cl}/bin/ld64.lld")
        endforeach()
      endif()
    endif()
    if(_mav_lang MATCHES "XX$")
      set(_mav_compiler "${_mav_cl}/bin/clang++")
    else()
      set(_mav_compiler "${_mav_cl}/bin/clang")
    endif()
    if(NOT EXISTS "${_mav_compiler}" OR IS_DIRECTORY "${_mav_compiler}")
      message(FATAL_ERROR "MavericksToolchain.cmake: pinned clang22 has no ${_mav_lang} compiler at ${_mav_compiler}")
    endif()
    set(CMAKE_${_mav_lang}_COMPILER "${_mav_compiler}")
    set(CMAKE_${_mav_lang}_COMPILER_TARGET "${CMAKE_OSX_ARCHITECTURES}-apple-macos${_mav_target}")
    if(CMAKE_OSX_ARCHITECTURES STREQUAL "arm64")
      set(CMAKE_${_mav_lang}_FLAGS_INIT "--no-default-config")
      if(_mav_lang MATCHES "XX$")
        string(APPEND CMAKE_${_mav_lang}_FLAGS_INIT " -nostdinc++ -isystem \"${CMAKE_OSX_SYSROOT}/usr/include/c++/v1\"")
      endif()
    endif()
  endforeach()
endif()
# spec: tests/umbrella-langs-portable-test.sh -- on both hosts use the explicitly selected LLVM toolset for Mach-O and respect a caller-supplied companion tool.
if(CMAKE_HOST_SYSTEM_NAME MATCHES "^(Linux|Darwin)$")
  foreach(_mav_lang OBJC C CXX OBJCXX)
    if(IS_ABSOLUTE "${CMAKE_${_mav_lang}_COMPILER}")
      get_filename_component(_mav_bin "${CMAKE_${_mav_lang}_COMPILER}" DIRECTORY)
      if(EXISTS "${_mav_bin}/llvm-install-name-tool")
        foreach(_mav_pair INSTALL_NAME_TOOL=llvm-install-name-tool AR=llvm-ar RANLIB=llvm-ranlib STRIP=llvm-strip NM=llvm-nm)
          string(REPLACE "=" ";" _mav_pair "${_mav_pair}")
          list(GET _mav_pair 0 _mav_var)
          list(GET _mav_pair 1 _mav_tool)
          if(EXISTS "${_mav_bin}/${_mav_tool}" AND NOT DEFINED CMAKE_${_mav_var})
            set(CMAKE_${_mav_var} "${_mav_bin}/${_mav_tool}" CACHE FILEPATH "clang22's ${_mav_tool}, which writes Mach-O")
          endif()
        endforeach()
        break()
      endif()
    endif()
  endforeach()
endif()
set(CMAKE_OSX_DEPLOYMENT_TARGET "${_mav_target}" CACHE STRING "pinned per arch" FORCE)
