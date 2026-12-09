#!/bin/bash
# Native MuJoCo USD libraries (libmujoco_usd, usdMjcf, mjcPhysics, usd_decoder_plugin)
# built against the conda-forge openusd. libmujoco itself is not affected by
# MUJOCO_WITH_USD in MuJoCo >= 4, so only the USD files are packaged.
set -euxo pipefail

NEWTON_SCHEMAS_PARENT="$(python -c 'import newton_usd_schemas, os; print(os.path.dirname(os.path.dirname(newton_usd_schemas.__file__)))')"

cmake ${CMAKE_ARGS} -GNinja -S "${SRC_DIR}" -B build_usd \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
      -DBUILD_SHARED_LIBS:BOOL=ON \
      -DBUILD_TESTING:BOOL=OFF \
      -DMUJOCO_BUILD_TESTS:BOOL=OFF \
      -DMUJOCO_BUILD_SIMULATE:BOOL=OFF \
      -DMUJOCO_BUILD_EXAMPLES:BOOL=OFF \
      -DMUJOCO_BUILD_STUDIO:BOOL=OFF \
      -DMUJOCO_USE_FILAMENT:BOOL=OFF \
      -DMUJOCO_ENABLE_RPATH:BOOL=OFF \
      -DMUJOCO_ENABLE_AVX:BOOL=OFF \
      -DMUJOCO_ENABLE_AVX_INTRINSICS:BOOL=OFF \
      -DMUJOCO_INSTALL_PLUGINS:BOOL=ON \
      -DMUJOCO_MACOS_UNEXPORTED_SYMBOLS_LIST:BOOL=OFF \
      -DMUJOCO_WITH_USD:BOOL=ON \
      -DMUJOCO_USD_SYSTEM_OPENUSD:BOOL=ON \
      -Dpxr_DIR="${PREFIX}" \
      -DPython3_EXECUTABLE="${PYTHON}" \
      "-DFETCHCONTENT_SOURCE_DIR_NEWTON-USD-SCHEMAS=${NEWTON_SCHEMAS_PARENT}" \
      -DFETCHCONTENT_SOURCE_DIR_MARCHINGCUBECPP="${SRC_DIR}/third_party/marchingcubecpp" \
      -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES="${RECIPE_DIR}/fetchcontent_to_find_package_provider.cmake"

cmake --build build_usd --config Release
# install everything into a staging directory, then copy only the USD files into
# the prefix (libmujoco & co. come from the libmujoco package)
DESTDIR="${SRC_DIR}/usd_stage" cmake --install build_usd --config Release
python "${RECIPE_DIR}/install_usd_files.py" "${SRC_DIR}/usd_stage${PREFIX}" "${PREFIX}"
