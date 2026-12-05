# MavericksDecisions.cmake -- forced explicit decisions (no silent defaults for
# decisions that matter). Currently: the app icon. include()d by Mavericks.cmake.
set(MAVERICKS_DECISIONS_DIR "${CMAKE_CURRENT_LIST_DIR}" CACHE INTERNAL "mavericks-shipyard root (decisions)")

include("${MAVERICKS_DECISIONS_DIR}/scripts/policy/icon-decision.cmake")

# mavericks_require_icon(TARGET <t> [ICNS <path>] [ALLOW_GENERIC])
#   Wire the declared ICNS into the bundle, or require the explicit generic opt-in
#   when no ICNS is given. A declared ICNS must exist. ALLOW_GENERIC (or
#   MAVERICKS_ALLOW_GENERIC_ICON=ON) also permits a registered placeholder.
function(mavericks_require_icon)
  cmake_parse_arguments(MRI "ALLOW_GENERIC" "TARGET;ICNS" "" ${ARGN})
  if(NOT MRI_TARGET)
    message(FATAL_ERROR "mavericks_require_icon: TARGET is required")
  endif()
  if(MRI_ICNS)
    shipyard_require_icon_file("${MRI_TARGET}" "${MRI_ICNS}" "${MRI_ALLOW_GENERIC}")
    get_filename_component(_mri_name "${MRI_ICNS}" NAME)
    set_source_files_properties("${MRI_ICNS}" PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
    target_sources(${MRI_TARGET} PRIVATE "${MRI_ICNS}")
    set_target_properties(${MRI_TARGET} PROPERTIES MACOSX_BUNDLE_ICON_FILE "${_mri_name}")
    message(STATUS "Mavericks: ${MRI_TARGET} ships app icon ${_mri_name}")
    return()
  endif()
  if(MRI_ALLOW_GENERIC OR MAVERICKS_ALLOW_GENERIC_ICON)
    message(STATUS "Mavericks: ${MRI_TARGET} ships the GENERIC icon by explicit opt-in")
    return()
  endif()
  message(FATAL_ERROR
    "mavericks_require_icon(${MRI_TARGET}): no icon decided. Provide ICNS <path/to.icns>, "
    "or opt into generic with ALLOW_GENERIC (or -DMAVERICKS_ALLOW_GENERIC_ICON=ON). "
    "Mavergreen apps must make an explicit icon decision.")
endfunction()
