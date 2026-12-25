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
if(DEFINED MAVERICKS_PRESET_BUILD_ROOT AND MAVERICKS_PRESET_BUILD_ROOT STREQUAL "")
  message(FATAL_ERROR "MAVERICKS_BUILD_ROOT is unset: set it, or configure through shipyard-cmake")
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
# spec: tests/toolchain-host-prefixes-test.sh -- find_path, find_library and find_package never search the
#       build host's own prefixes, those PATH implies, their include and library directories, or the host's
#       frameworks, on any host (shipyard QUEUE 398): what is there is the host's, never the target's
#       (Linux's /usr/include/zstd.h, a Mac's /usr/local/lib/libfuse.dylib and macFUSE.framework). The
#       pinned SDK and a product's CMAKE_PREFIX_PATH are searched as before. A product that must reach one
#       removes it from CMAKE_SYSTEM_IGNORE_PREFIX_PATH or CMAKE_SYSTEM_IGNORE_PATH itself, after this file,
#       and says why.
# platform: CMake's own prefix comes from CMAKE_ROOT, never a name: pkgsrc's CMake adds /opt/pkg as a prefix
#           and /opt/pkg/include and /opt/pkg/lib as directories (its patched Platform/UnixPaths.cmake),
#           which a prefix alone does not cover; Linux's is /usr, the cmake product's its own prefix.
get_filename_component(_mav_cmake_prefix "${CMAKE_ROOT}/../.." ABSOLUTE)
foreach(_mav_p / /usr /usr/local /usr/X11R6 /usr/pkg /opt /sw /opt/local /opt/homebrew "${_mav_cmake_prefix}")
  list(APPEND CMAKE_SYSTEM_IGNORE_PREFIX_PATH "${_mav_p}")
  string(REGEX REPLACE "/$" "" _mav_p "${_mav_p}")
  list(APPEND CMAKE_SYSTEM_IGNORE_PATH "${_mav_p}/include" "${_mav_p}/lib")
endforeach()
list(APPEND CMAKE_SYSTEM_IGNORE_PATH /usr/include/X11 /usr/lib/X11
     ~/Library/Frameworks "$ENV{HOME}/Library/Frameworks" /Library/Frameworks /Network/Library/Frameworks
     /System/Library/Frameworks /Library/Developer/CommandLineTools/Library/Frameworks)
# platform: find_package also takes every PATH entry as a prefix, and the parent of one ending in bin or
#           sbin, under any CMake: the family cmake found pkgsrc's expat, fmt and AOM through /opt/pkg/bin.
#           find_program still searches PATH itself; only find_package's prefixes are ignored. A prefix the
#           caller names in CMAKE_PREFIX_PATH (-D or the environment) is kept: an ignored prefix is ignored there too.
string(REPLACE ":" ";" _mav_path "$ENV{PATH}")
string(REPLACE ":" ";" _mav_keep "$ENV{CMAKE_PREFIX_PATH}")
list(APPEND _mav_keep ${CMAKE_PREFIX_PATH})
list(TRANSFORM _mav_keep REPLACE "/+$" "")
foreach(_mav_p IN LISTS _mav_path)
  string(REGEX REPLACE "/+$" "" _mav_p "${_mav_p}")
  string(REGEX REPLACE "/s?bin$" "" _mav_q "${_mav_p}")
  foreach(_mav_d "${_mav_p}" "${_mav_q}")
    if(_mav_d AND NOT _mav_d IN_LIST _mav_keep)
      list(APPEND CMAKE_SYSTEM_IGNORE_PREFIX_PATH "${_mav_d}")
    endif()
  endforeach()
endforeach()
# platform: pkg-config reads the host's own .pc files and hands find_* their directories as hints, which no
#           ignore list covers (FindLibXml2 reached /opt/pkg/include/libxml2 that way), so its default search is
#           the SDK's; PKG_CONFIG_PATH and the PkgConfig module's CMAKE_PREFIX_PATH entries still reach a
#           product's own, and a PKG_CONFIG_LIBDIR the caller set is kept.
if(NOT DEFINED ENV{PKG_CONFIG_LIBDIR})
  set(ENV{PKG_CONFIG_LIBDIR} "${CMAKE_OSX_SYSROOT}/usr/lib/pkgconfig")
endif()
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
      set(CMAKE_${_mav_lang}_COMPILER "${_mav_cl}/bin/clang++")
    else()
      set(CMAKE_${_mav_lang}_COMPILER "${_mav_cl}/bin/clang")
    endif()
    set(CMAKE_${_mav_lang}_COMPILER_TARGET "${CMAKE_OSX_ARCHITECTURES}-apple-macos${_mav_target}")
    if(CMAKE_OSX_ARCHITECTURES STREQUAL "arm64")
      set(CMAKE_${_mav_lang}_FLAGS_INIT "--no-default-config")
      if(_mav_lang MATCHES "XX$")
        string(APPEND CMAKE_${_mav_lang}_FLAGS_INIT " -nostdinc++ -isystem \"${CMAKE_OSX_SYSROOT}/usr/include/c++/v1\"")
      endif()
    elseif(MAVERICKS_RECAULK_NO_CPU_DISPATCH)
      # spec: tests/linux-toolchain-test.sh -- a product that sets MAVERICKS_RECAULK_NO_CPU_DISPATCH keeps
      #       clang.cfg, so links Recaulk, and defines RECAULK_NO_CPU_DISPATCH in every language that can
      #       include math.h: Recaulk then takes its software paths, never its FMA/AVX2 ones.
      # platform: avxemu refuses VEX/FMA instructions in its own __text. arm64 has no Recaulk.
      set(CMAKE_${_mav_lang}_FLAGS_INIT "-DRECAULK_NO_CPU_DISPATCH")
    endif()
  endforeach()
  foreach(_mav_lang OBJC C CXX OBJCXX)
    if(IS_ABSOLUTE "${CMAKE_${_mav_lang}_COMPILER}")
      get_filename_component(_mav_bin "${CMAKE_${_mav_lang}_COMPILER}" DIRECTORY)
      if(EXISTS "${_mav_bin}/llvm-install-name-tool")
        foreach(_mav_pair INSTALL_NAME_TOOL=llvm-install-name-tool AR=llvm-ar RANLIB=llvm-ranlib STRIP=llvm-strip NM=llvm-nm)
          string(REPLACE "=" ";" _mav_pair "${_mav_pair}")
          list(GET _mav_pair 0 _mav_var)
          list(GET _mav_pair 1 _mav_tool)
          if(EXISTS "${_mav_bin}/${_mav_tool}")
            set(CMAKE_${_mav_var} "${_mav_bin}/${_mav_tool}" CACHE FILEPATH "clang22's ${_mav_tool}, which writes Mach-O")
          endif()
        endforeach()
        break()
      endif()
    endif()
  endforeach()
endif()
set(CMAKE_OSX_DEPLOYMENT_TARGET "${_mav_target}" CACHE STRING "pinned per arch" FORCE)
