# mavericks_reject_placeholder_icon(<target> <icns>)
#   FATAL if <icns> is a registered PLACEHOLDER (scripts/placeholder-icons.sha256), unless
#   MAVERICKS_ALLOW_GENERIC_ICON=ON (the explicit opt-in). A Mavergreen product must not ship
#   a placeholder icon it never chose. The denylist path is overridable via
#   MAVERICKS_PLACEHOLDER_DENYLIST (for tests). Reused by mavericks_require_icon and the Sparkle
#   updater so BOTH icon entry points are gated.
function(mavericks_reject_placeholder_icon target icns)
  if(MAVERICKS_ALLOW_GENERIC_ICON)
    return()
  endif()
  set(_registered "${MAVERICKS_DECISIONS_DIR}/scripts/placeholder-icons.sha256")
  set(_supplemental "")
  if(MAVERICKS_PLACEHOLDER_DENYLIST)
    set(_supplemental "${MAVERICKS_PLACEHOLDER_DENYLIST}")
  endif()
  set(_icnshash "")
  if(EXISTS "${icns}")
    file(SHA256 "${icns}" _icnshash)
    string(TOLOWER "${_icnshash}" _icnshash)
  endif()
  # spec: tests/require_icon.bats -- an additional list cannot suppress a registered hash.
  foreach(_denylist IN ITEMS "${_registered}" "${_supplemental}")
    if(_denylist STREQUAL "")
      continue()
    endif()
    if(NOT EXISTS "${_denylist}" OR IS_DIRECTORY "${_denylist}")
      message(FATAL_ERROR "mavericks: cannot check ${target}'s icon without placeholder hash registry '${_denylist}'")
    endif()
    if(_icnshash STREQUAL "")
      continue()
    endif()
    file(STRINGS "${_denylist}" _lines)
    foreach(_line IN LISTS _lines)
      string(STRIP "${_line}" _line)
      if(_line STREQUAL "" OR _line MATCHES "^#")
        continue()
      endif()
      string(REGEX MATCH "^[0-9a-fA-F]+" _banned "${_line}")
      string(TOLOWER "${_banned}" _banned)
      if(_banned STREQUAL _icnshash)
        message(FATAL_ERROR
          "mavericks: ${target} ships a known PLACEHOLDER icon (${icns}, sha256 ${_icnshash}). "
          "Replace it with real artwork, or set -DMAVERICKS_ALLOW_GENERIC_ICON=ON to ship a generic "
          "icon on purpose. Mavergreen products must not ship an unopted placeholder icon.")
      endif()
    endforeach()
  endforeach()
endfunction()

# The icon entry points validate a supplied path before considering the explicit placeholder opt-in.
function(shipyard_require_icon_file target icns allow_generic)
  if(NOT EXISTS "${icns}" OR IS_DIRECTORY "${icns}")
    message(FATAL_ERROR
      "mavericks: declared icon '${icns}' for ${target} is not an icon file. "
      "Refusing to build ${target} with a missing or invalid icon.")
  endif()
  if(NOT allow_generic)
    mavericks_reject_placeholder_icon("${target}" "${icns}")
  endif()
endfunction()
