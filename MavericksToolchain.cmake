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
# spec: tests/toolchain-host-paths-test.sh -- at the end of a top-level configure, every cache entry that holds a
#       header directory, library, framework or package directory found in the build host's own places is named
#       in one error, with its value (shipyard QUEUE 398): what is there is the host's, never
#       the target's. The host's own places are everything outside the SDK, the source and build trees,
#       /usr/local/mavergreen (~/.local/mavergreen on Linux without root) and every prefix the caller or the
#       project named: CMAKE_PREFIX_PATH, CMAKE_FIND_ROOT_PATH, CMAKE_INCLUDE_PATH, CMAKE_LIBRARY_PATH,
#       CMAKE_FRAMEWORK_PATH and <Pkg>_ROOT as variable or environment; a PKG_CONFIG_PATH entry's whole prefix;
#       an environment <Pkg>_DIR that holds that package's config file; and every value given with -D, on this
#       configure or an earlier one, CMAKE_INSTALL_PREFIX, CMAKE_STAGING_PREFIX and CMAKE_SYSTEM_PREFIX_PATH among
#       them, though an install or staging prefix of /, /usr or /usr/local says where to install, not where to
#       look, and never counts. Not recognised, so what they alone name is reported: a relative -D value (a
#       reconfigure would resolve it against wherever it ran), a value a -C script sets, and CMAKE_INSTALL_PREFIX
#       from the environment. A typed -D whose value is NOTFOUND keeps its help text when a find fills it, so from
#       the next configure that one directory counts as named. Programs never count; any existing directory in a PATH entry does, header or not (an APP_CONFDIR of /etc is reported). It only reads: no find is changed. It runs in
#       every project this toolchain configures, MavericksShipyard loaded or not, and never in try_compile; CMake
#       before 3.19 has no cmake_language(DEFER) and skips it, configuring as before. The list is also written to
#       <build>/mavericks-host-paths.txt, one "VARIABLE<TAB>PATH" line each. An error (SEND_ERROR: the configure
#       goes on, so every one is named, and nothing is generated), with no switch to turn it off. For a host copy
#       that is meant, the way out is each entry's own -D with its whole value (which, for a directory, also excuses
#       what is found under it later), given to the project named (its
#       source directory is printed: an ExternalProject child's configure takes it through CMAKE_ARGS, as the
#       outer -D does not reach it); for one that is not, building it for 10.9, naming its prefix, and a fresh
#       build directory, since the host's flags stay in the cache (pkg-config's <PREFIX>_CFLAGS).
#       Silence is not proof. It does not see: a path that never reaches the cache (a find result the project
#       unsets, a hand-written -I); a configure that stops in FATAL_ERROR, which runs no deferred call; an
#       upstream project a build script configures later, until that configure runs and its output is read; a
#       find in the project's own cmake_language(DEFER) or a prefix named only in a subdirectory; a cache entry
#       whose name holds an unbalanced bracket, nor, since it breaks the list of names, some entries after it.
# platform: a -D value is known by its help text, "No help, variable specified on the command line.", which CMake
#           gives the entry on every configure that names it, even an entry a find or set(CACHE) made before
#           (measured on CMake 3.19.8, 3.31.6, 4.2.3 and 4.5.1; 4.5 gives CMAKE_INSTALL_PREFIX and
#           CMAKE_STAGING_PREFIX their documentation instead, matched by its first words), and which a find
#           replaces; so it is read when this file first loads in a configure, before any find, and kept in the
#           cache for later configures.
# platform: both functions are defined under cmake_policy(VERSION 3.19), which they record and run under, so a
#           project's old policies (2.8.12's CMP0054 on quoted arguments, say) cannot change them.
get_property(_mav_in_try GLOBAL PROPERTY IN_TRY_COMPILE)
get_property(_mav_deferred GLOBAL PROPERTY _MAVERICKS_HOST_PATHS_DEFERRED)
if(NOT CMAKE_VERSION VERSION_LESS 3.19 AND NOT _mav_in_try AND NOT _mav_deferred)
  set_property(GLOBAL PROPERTY _MAVERICKS_HOST_PATHS_DEFERRED TRUE)
  cmake_policy(PUSH)
  cmake_policy(VERSION 3.19)
function(_mavericks_host_paths_record_caller)
  get_cmake_property(_cache CACHE_VARIABLES)
  set(_named "$CACHE{_MAVERICKS_HOST_PATHS_NAMED}")
  foreach(_v IN LISTS _cache)
    get_property(_help CACHE "${_v}" PROPERTY HELPSTRING)
    if(_v MATCHES "^(CMAKE_|_)" AND NOT _v MATCHES "^CMAKE_(INSTALL_PREFIX|STAGING_PREFIX|SYSTEM_PREFIX_PATH)$")
      continue()
    endif()
    # platform: CMake 4.5 gives a -D of a variable it documents that documentation instead (measured on 4.5.1)
    if(NOT _help STREQUAL "No help, variable specified on the command line."
       AND NOT (_v STREQUAL "CMAKE_INSTALL_PREFIX"
                AND _help MATCHES "^Install directory prepended to all install\\(\\) destinations\\.")
       AND NOT (_v STREQUAL "CMAKE_STAGING_PREFIX" AND _help MATCHES "^Install path to use when "))
      continue()
    endif()
    set(_val "$CACHE{${_v}}")
    foreach(_p IN LISTS _val)
      if(IS_ABSOLUTE "${_p}"
         AND NOT (_v MATCHES "^CMAKE_(INSTALL|STAGING)_PREFIX$" AND _p MATCHES "^/+(usr(/+local)?)?/*$"))
        list(APPEND _named "${_p}")
      endif()
    endforeach()
  endforeach()
  list(REMOVE_DUPLICATES _named)
  set(_MAVERICKS_HOST_PATHS_NAMED "${_named}" CACHE INTERNAL "MavericksToolchain.cmake: what -D named")
endfunction()
function(_mavericks_host_paths_report)
  set(_ok "${CMAKE_OSX_SYSROOT}" "${CMAKE_SOURCE_DIR}" "${CMAKE_BINARY_DIR}" /usr/local/mavergreen
          "$ENV{HOME}/.local/mavergreen" $CACHE{_MAVERICKS_HOST_PATHS_NAMED})
  foreach(_v CMAKE_PREFIX_PATH CMAKE_FIND_ROOT_PATH CMAKE_INCLUDE_PATH CMAKE_LIBRARY_PATH CMAKE_FRAMEWORK_PATH)
    list(APPEND _ok ${${_v}})
  endforeach()
  get_cmake_property(_vars VARIABLES)
  foreach(_v IN LISTS _vars)
    if(_v MATCHES "_ROOT$" AND NOT _v MATCHES "^(CMAKE|_)")
      list(APPEND _ok ${${_v}})
    endif()
  endforeach()
  # platform: the environment's search variables, <Pkg>_ROOT among them, and a PKG_CONFIG_PATH entry's prefix;
  #           [ ] and \ are made inert first, or an unbalanced one would hide every variable after it
  execute_process(COMMAND "${CMAKE_COMMAND}" -E environment OUTPUT_VARIABLE _env ERROR_QUIET)
  string(REPLACE "\\" "<mav-bs>" _env "${_env}")
  string(REPLACE "[" "<mav-lb>" _env "${_env}")
  string(REPLACE "]" "<mav-rb>" _env "${_env}")
  string(REPLACE ";" "<mav-sc>" _env "${_env}")
  string(REPLACE "\n" ";" _env "${_env}")
  foreach(_l IN LISTS _env)
    # platform: an environment <Pkg>_DIR counts only where it holds that package's config file, as find_package
    #           reads it: DEVELOPER_DIR names the Command Line Tools, whose frameworks are the host's.
    if(_l MATCHES "^([A-Za-z0-9_]+)_DIR=(/.*)$")
      string(TOLOWER "${CMAKE_MATCH_1}" _lc)
      if(EXISTS "${CMAKE_MATCH_2}/${CMAKE_MATCH_1}Config.cmake" OR EXISTS "${CMAKE_MATCH_2}/${_lc}-config.cmake")
        list(APPEND _ok "${CMAKE_MATCH_2}")
      endif()
    elseif(_l MATCHES "^(CMAKE_PREFIX_PATH|CMAKE_INCLUDE_PATH|CMAKE_LIBRARY_PATH|CMAKE_FRAMEWORK_PATH|[A-Za-z0-9_]+_ROOT|PKG_CONFIG_PATH)=(.*)$")
      set(_n "${CMAKE_MATCH_1}")
      string(REPLACE ":" ";" _vals "${CMAKE_MATCH_2}")
      if(_n STREQUAL "PKG_CONFIG_PATH")
        list(TRANSFORM _vals REPLACE "/(lib|share)/pkgconfig/*$" "")
      endif()
      list(APPEND _ok ${_vals})
    endif()
  endforeach()
  get_cmake_property(_cache CACHE_VARIABLES)
  set(_cand "")
  foreach(_v IN LISTS _cache)
    get_property(_type CACHE "${_v}" PROPERTY TYPE)
    if(_v MATCHES "^(CMAKE_|_)")
      continue()
    endif()
    if(_type STREQUAL "PATH"
       OR (_type STREQUAL "FILEPATH" AND "$CACHE{${_v}}" MATCHES "(\\.(a|dylib|tbd|so(\\.[0-9]+)*|h|hh|hpp|hxx|cmake|pc)|\\.framework(/.*)?)$")
       OR (_type STREQUAL "INTERNAL" AND _v MATCHES "_(INCLUDE_DIRS|INCLUDEDIR|LIBRARY_DIRS|LIBDIR|LINK_LIBRARIES)$"))
      list(APPEND _cand "${_v}")
    endif()
  endforeach()
  set(_roots "")
  foreach(_r IN LISTS _ok)
    if(IS_ABSOLUTE "${_r}" AND NOT _r MATCHES "<mav-")
      get_filename_component(_r "${_r}" REALPATH)
      list(APPEND _roots "${_r}")
    endif()
  endforeach()
  set(_found "")
  set(_lines "")
  set(_fix "")
  set(_lsep FALSE)
  foreach(_v IN LISTS _cand)
    set(_val "$CACHE{${_v}}")
    set(_uniq "${_val}")
    list(REMOVE_DUPLICATES _uniq)
    set(_host FALSE)
    foreach(_p IN LISTS _uniq)
      if(NOT IS_ABSOLUTE "${_p}" OR _p MATCHES "-NOTFOUND$" OR NOT EXISTS "${_p}")
        continue()
      endif()
      get_filename_component(_rp "${_p}" REALPATH)
      set(_mine FALSE)
      foreach(_r IN LISTS _roots)
        string(FIND "${_rp}/" "${_r}/" _at)
        if(_at EQUAL 0 OR _r STREQUAL "/")
          set(_mine TRUE)
          break()
        endif()
      endforeach()
      if(NOT _mine)
        string(APPEND _found "  ${_v} = ${_p}\n")
        string(APPEND _lines "${_v}\t${_p}\n")
        set(_host TRUE)
      endif()
    endforeach()
    # spec: tests/toolchain-host-paths-test.sh -- the way out is the entry's own -D, with its whole value, which
    #       makes that value the caller's; as a -D value names a root, a directory also excuses what is found under it
    #       later. A prefix would not do (a project that sets CMAKE_PREFIX_PATH itself, a library linked from outside
    #       its prefix, /etc giving "/", and other finds moved). Each is single-quoted for sh, a ' as '\'', so a $, (
    #       or quote in a path is pasted as it is.
    if(_host)
      string(REPLACE "'" "'\\''" _q "${_val}")
      string(APPEND _fix "    '-D${_v}=${_q}'\n")
      if(_val MATCHES ";")
        set(_lsep TRUE)
      endif()
    endif()
  endforeach()
  file(WRITE "${CMAKE_BINARY_DIR}/mavericks-host-paths.txt" "${_lines}")
  if(_found)
    string(CONCAT _head "MavericksToolchain.cmake: these were found on the build host itself, not in the Mac OS X SDK "
      "or a prefix this build named, so they are the host's and may not be what a 10.9 Mac has:\n${_found}"
      "If the host's copy is meant, configure the project in ${CMAKE_SOURCE_DIR} again with these, one argument "
      "each (through ExternalProject_Add's CMAKE_ARGS, or the script that configures it, when another project "
      "does):\n")
    set(_ls "")
    if(_lsep)
      string(CONCAT _ls "A value holding ; is cut at the first one in ExternalProject_Add's CMAKE_ARGS unless it "
        "sets LIST_SEPARATOR, and the value uses that separator in place of each ; (LIST_SEPARATOR |, with |).\n")
    endif()
    message(SEND_ERROR "${_head}${_fix}${_ls}"
      "If not, build it for 10.9, name its prefix in CMAKE_PREFIX_PATH (or <Package>_ROOT), and configure in a "
      "fresh build directory. The list is in ${CMAKE_BINARY_DIR}/mavericks-host-paths.txt (shipyard QUEUE 398).")
  endif()
endfunction()
  cmake_policy(POP)
  _mavericks_host_paths_record_caller()
  cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _mavericks_host_paths_report)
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
