#   usage: include(MavericksMode)
#          Sets MAVERICKS_MODE to "mavericks" on an OS X 10.9.x host and "modern" on every other host,
#          and stops the configure when MAVERICKS_EXPECTED_MODE is defined.
#          mavericks_build_mode(<out_var>) sets <out_var> the same way, for a consumer that layers
#          modes of its own on top. scripts/mavericks_mode.sh is the sh companion.

if(NOT APPLE)
  message(FATAL_ERROR "mavericks-* builds target macOS.")
endif()

# spec: tests/mavericks-mode-test.sh -- both entrypoints use one classifier.
set_property(GLOBAL PROPERTY MAVERICKS_MODE_SCRIPT "${CMAKE_CURRENT_LIST_DIR}/scripts/mavericks_mode.sh")
function(mavericks_build_mode out_var)
  get_property(_script GLOBAL PROPERTY MAVERICKS_MODE_SCRIPT)
  execute_process(COMMAND sh "${_script}" OUTPUT_STRIP_TRAILING_WHITESPACE
    OUTPUT_VARIABLE _mode RESULT_VARIABLE _status)
  if(NOT _status STREQUAL "0" OR NOT _mode MATCHES "^(mavericks|modern)$")
    message(FATAL_ERROR "The shared host mode classifier did not return a build mode.")
  endif()
  set(${out_var} "${_mode}" PARENT_SCOPE)
endfunction()

if(DEFINED MAVERICKS_EXPECTED_MODE)
  message(FATAL_ERROR "MAVERICKS_EXPECTED_MODE is gone: every shipyard preset configures on every host. Drop it from your preset and inherit mavericks-x86_64 or macos-arm64 (a build directory from an older shipyard caches it: reconfigure with --fresh).")
endif()

mavericks_build_mode(MAVERICKS_MODE)
message(STATUS "mavericks build mode: ${MAVERICKS_MODE}")
