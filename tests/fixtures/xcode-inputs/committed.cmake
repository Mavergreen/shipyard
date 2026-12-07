# usage: cmake -DMODULE_DIR=<dir> -DPROJECT=<xcodeproj> -DTARGETS=<a;b> -DPREFIXES=<A;B> -DCOMMITTED=<file>
#              [-DMAVERICKS_REGENERATE_XCODE_EXPORT=ON -DCOMPILER=<path> -DOUT=<dir>] -DRESULT=<file> -P committed.cmake
#        uses (or, regenerating, writes then uses) a committed export and writes the file it settled on
cmake_minimum_required(VERSION 3.19)
list(APPEND CMAKE_MODULE_PATH "${MODULE_DIR}")
include(MavericksXcodeInputs)
set(extra)
if(MAVERICKS_REGENERATE_XCODE_EXPORT)
  set(extra HOST_COMPILER "${COMPILER}" OUTPUT_DIR "${OUT}")
endif()
mavericks_export_xcode_sources(file PROJECT "${PROJECT}" TARGETS ${TARGETS} PREFIXES ${PREFIXES}
  COMMITTED "${COMMITTED}" ${extra})
file(WRITE "${RESULT}" "${file}")
