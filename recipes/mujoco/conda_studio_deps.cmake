# conda_studio_deps.cmake
#
# Included with CMAKE_PROJECT_mujoco_INCLUDE (i.e. right after project(mujoco),
# once the languages are enabled) by build_studio.sh / bld_studio.bat.
# Studio / Filament: map the conda-forge filament, sdl2 and libwebp packages to
# the target names that MuJoCo's FetchPackage() calls check for, so that nothing
# is fetched and built from source.
if(MUJOCO_USE_FILAMENT OR MUJOCO_BUILD_STUDIO)
  set(CMAKE_FIND_PACKAGE_TARGETS_GLOBAL ON)
  if(MUJOCO_USE_FILAMENT)
    find_package(Filament CONFIG REQUIRED)
    foreach(_mj_filament_target filament image ktxreader)
      if(NOT TARGET ${_mj_filament_target})
        add_library(${_mj_filament_target} INTERFACE IMPORTED GLOBAL)
        set_target_properties(${_mj_filament_target} PROPERTIES
          INTERFACE_LINK_LIBRARIES Filament::${_mj_filament_target})
      endif()
    endforeach()
    if(NOT TARGET matc)
      find_program(MUJOCO_CONDA_MATC matc REQUIRED)
      add_executable(matc IMPORTED GLOBAL)
      set_target_properties(matc PROPERTIES IMPORTED_LOCATION "${MUJOCO_CONDA_MATC}")
    endif()
  endif()
  if(MUJOCO_BUILD_STUDIO)
    find_package(SDL2 CONFIG REQUIRED)
    foreach(_mj_sdl2_target sdl2 SDL2::SDL2-static)
      if(NOT TARGET ${_mj_sdl2_target})
        add_library(${_mj_sdl2_target} INTERFACE IMPORTED GLOBAL)
        set_target_properties(${_mj_sdl2_target} PROPERTIES INTERFACE_LINK_LIBRARIES SDL2::SDL2)
      endif()
    endforeach()
    find_package(WebP CONFIG REQUIRED)
    if(NOT TARGET webp)
      add_library(webp INTERFACE IMPORTED GLOBAL)
      set_target_properties(webp PROPERTIES INTERFACE_LINK_LIBRARIES WebP::webp)
    endif()
  endif()
endif()
