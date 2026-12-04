# spec: tests/mavericks-presets-test.sh -- an empty preset build root fails before toolchain setup.
if(DEFINED MAVERICKS_PRESET_BUILD_ROOT AND MAVERICKS_PRESET_BUILD_ROOT STREQUAL "")
  message(FATAL_ERROR "MAVERICKS_BUILD_ROOT is unset: set it, or configure through shipyard-cmake")
endif()
