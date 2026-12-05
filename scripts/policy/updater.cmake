# spec: tests/updater-clang22-darwin-test.sh -- the updater owns its compiler family, linker and deployment-target flags.
function(shipyard_updater_compiler_flags target)
  target_compile_options(${target} PRIVATE -fobjc-arc)
  if(CMAKE_OBJC_COMPILER_ID STREQUAL "Clang")
    if(NOT CMAKE_OBJC_COMPILER_VERSION MATCHES "^22\\.")
      message(FATAL_ERROR
        "mavericks_add_updater_app(${target}): the updater builds with clang22, the family's LLVM 22, but "
        "this configure's OBJC compiler is Clang ${CMAKE_OBJC_COMPILER_VERSION} (${CMAKE_OBJC_COMPILER}).")
    endif()
    target_compile_options(${target} PRIVATE --no-default-config)
    target_link_options(${target} PRIVATE --no-default-config -fuse-ld=lld)
    list(LENGTH CMAKE_OSX_ARCHITECTURES _narch)
    if(_narch EQUAL 1 AND CMAKE_OSX_DEPLOYMENT_TARGET)
      set(_target "${CMAKE_OSX_ARCHITECTURES}-apple-macos${CMAKE_OSX_DEPLOYMENT_TARGET}")
      if(CMAKE_OBJC_COMPILER_TARGET AND NOT CMAKE_OBJC_COMPILER_TARGET STREQUAL _target)
        message(FATAL_ERROR
          "mavericks_add_updater_app(${target}): CMAKE_OBJC_COMPILER_TARGET is '${CMAKE_OBJC_COMPILER_TARGET}', "
          "but this configure's arch and deployment target make the updater's target ${_target}.")
      endif()
      target_compile_options(${target} PRIVATE "--target=${_target}")
      target_link_options(${target} PRIVATE "--target=${_target}")
    endif()
  elseif(CMAKE_OBJC_COMPILER_ID STREQUAL "AppleClang")
    message(WARNING
      "mavericks_add_updater_app(${target}): built with ${CMAKE_OBJC_COMPILER_ID} (${CMAKE_OBJC_COMPILER}). "
      "The updater builds with clang22 on every host; configure with -DCMAKE_OBJC_COMPILER=<clang22>/bin/clang "
      "(SKILL.md \"Sparkle updater\").")
  else()
    message(FATAL_ERROR
      "mavericks_add_updater_app(${target}): unsupported Objective-C compiler ${CMAKE_OBJC_COMPILER_ID} (${CMAKE_OBJC_COMPILER}). Use the pinned clang22.")
  endif()
endfunction()

# spec: tests/updater_rebuild.bats -- copying metadata is a dependency of the updater, independent of relinking.
function(shipyard_refresh_updater_plist target source_plist bundle)
  add_custom_target(${target}_info_plist
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${bundle}/Contents"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${source_plist}" "${bundle}/Contents/Info.plist"
    VERBATIM)
  add_dependencies(${target} ${target}_info_plist)
endfunction()
