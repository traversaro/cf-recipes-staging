#!/bin/bash
# MuJoCo Studio: the Filament renderer, the Studio platform library and the
# mujoco_studio executable (C++), then the upstream `mujoco-studio` Python
# distribution built against them, like upstream's build_steps.sh does
# (install_studio_platform + python/studio/make_sdist.sh), but with the
# conda-forge filament, sdl2, libwebp, abseil packages.
set -euxo pipefail

if [[ "${target_platform}" == osx-* ]]; then
    CXXFLAGS="${CXXFLAGS} -D_LIBCPP_DISABLE_AVAILABILITY"
fi

TP="${SRC_DIR}/third_party"
cmake ${CMAKE_ARGS} -GNinja -S "${SRC_DIR}" -B build_studio \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
      -DBUILD_SHARED_LIBS:BOOL=ON \
      -DBUILD_TESTING:BOOL=OFF \
      -DMUJOCO_BUILD_TESTS:BOOL=OFF \
      -DMUJOCO_BUILD_SIMULATE:BOOL=OFF \
      -DMUJOCO_BUILD_EXAMPLES:BOOL=OFF \
      -DMUJOCO_BUILD_STUDIO:BOOL=ON \
      -DMUJOCO_USE_FILAMENT:BOOL=ON \
      -DMUJOCO_ENABLE_RPATH:BOOL=OFF \
      -DMUJOCO_ENABLE_AVX:BOOL=OFF \
      -DMUJOCO_ENABLE_AVX_INTRINSICS:BOOL=OFF \
      -DMUJOCO_MACOS_UNEXPORTED_SYMBOLS_LIST:BOOL=OFF \
      -DMUJOCO_STUDIO_ASSETS_INSTALL_DIR=share/mujoco/studio \
      -DCMAKE_POSITION_INDEPENDENT_CODE:BOOL=ON \
      -DFETCHCONTENT_SOURCE_DIR_MARCHINGCUBECPP="${TP}/marchingcubecpp" \
      -DFETCHCONTENT_SOURCE_DIR_DEAR_IMGUI="${TP}/dear_imgui" \
      -DFETCHCONTENT_SOURCE_DIR_IMPLOT="${TP}/implot" \
      -DFETCHCONTENT_SOURCE_DIR_ATKINSON_HYPERLEGIBLE_MONO="${TP}/atkinson_hyperlegible_mono" \
      -DFETCHCONTENT_SOURCE_DIR_ATKINSON_HYPERLEGIBLE_NEXT="${TP}/atkinson_hyperlegible_next" \
      -DFETCHCONTENT_SOURCE_DIR_FONT_AWESOME="${TP}/font_awesome" \
      -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES="${RECIPE_DIR}/fetchcontent_to_find_package_provider.cmake" \
      -DCMAKE_PROJECT_mujoco_INCLUDE="${RECIPE_DIR}/conda_studio_deps.cmake"

cmake --build build_studio --config Release --target mujoco_studio mujoco_studio_assets

# mujoco_studio + share/mujoco/studio/assets (libmujoco comes from the libmujoco package)
cmake --install build_studio --config Release --component studio

# "Studio platform SDK" (static archives + headers + assets) for the Python build
python "${RECIPE_DIR}/make_studio_sdk.py" build_studio "${SRC_DIR}" "${PREFIX}" "${SRC_DIR}/studio_sdk"

cd "${SRC_DIR}/python/studio"
bash -xe make_sdist.sh
cd dist
export MUJOCO_PATH="${SRC_DIR}/studio_sdk"
# The SDK lives outside the prefix: let find_library/find_path look outside the
# CMAKE_FIND_ROOT_PATH that conda sets, and use the SDK headers (which include
# the studio, renderer, Dear ImGui and ImPlot headers) for MUJOCO_INCLUDE.
export MUJOCO_CMAKE_ARGS="-DMUJOCO_PYTHON_USE_SYSTEM_PYBIND11:BOOL=ON -DCMAKE_POSITION_INDEPENDENT_CODE:BOOL=ON ${CMAKE_ARGS} -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=BOTH -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=BOTH -DMUJOCO_INCLUDE=${SRC_DIR}/studio_sdk/include -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${RECIPE_DIR}/fetchcontent_to_find_package_provider.cmake"
python -m pip install --no-deps --no-build-isolation -vv mujoco_studio-*.tar.gz
