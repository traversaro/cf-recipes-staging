# fetchcontent_to_find_package_provider.cmake
#
# Redirect FetchContent_MakeAvailable(<dep>) to find_package(<dep> REQUIRED), so that
# conda-forge packages are used instead of downloading and building vendored copies.
# Dependencies that are not packaged on conda-forge are listed in
# MUJOCO_CONDA_FETCHCONTENT_PASSTHROUGH and still fetched as usual.
cmake_minimum_required(VERSION 3.24)

include(FetchContent)

# - marchingcubecpp: single header, not packaged on conda-forge
# - newton-usd-schemas: schema files only, taken from the conda-forge
#   newton-usd-schemas package through FETCHCONTENT_SOURCE_DIR_NEWTON-USD-SCHEMAS
# (the recipe sets FETCHCONTENT_SOURCE_DIR_<NAME>, so nothing is downloaded)
# - dear_imgui, implot (built from source with MuJoCo's own CMake, including the
#   SDL2/OpenGL3 backends) and the Studio fonts: recipe sources
set(MUJOCO_CONDA_FETCHCONTENT_PASSTHROUGH
  marchingcubecpp
  newton-usd-schemas
  dear_imgui
  implot
  atkinson_hyperlegible_mono
  atkinson_hyperlegible_next
  font_awesome
)


macro(fetchcontent_to_find_package_provider method dep_name)
  if("${method}" STREQUAL "FETCHCONTENT_MAKEAVAILABLE_SERIAL")
    if("${dep_name}" IN_LIST MUJOCO_CONDA_FETCHCONTENT_PASSTHROUGH)
      message(STATUS "fetchcontent_to_find_package_provider: fetching ${dep_name} (not packaged on conda-forge)")
    else()
      message(STATUS "fetchcontent_to_find_package_provider: redirecting FetchContent_MakeAvailable(${dep_name}) to find_package(${dep_name} REQUIRED)")
      find_package(${dep_name} REQUIRED)
      FetchContent_SetPopulated(${dep_name})
    endif()
  endif()
endmacro()

cmake_language(
  SET_DEPENDENCY_PROVIDER fetchcontent_to_find_package_provider
  SUPPORTED_METHODS
    FETCHCONTENT_MAKEAVAILABLE_SERIAL
)
