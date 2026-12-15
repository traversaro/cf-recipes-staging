#!/bin/bash
set -euxo pipefail
cd "${SRC_DIR}/python/usd"
bash -xe make_sdist.sh
cd dist
export MUJOCO_PATH="${PREFIX}"
export MUJOCO_PLUGIN_PATH="${PREFIX}/bin/mujoco_plugin"
export MUJOCO_USD_BUNDLE_LIBRARIES=0
export MUJOCO_CMAKE_ARGS="-DMUJOCO_USD_SYSTEM_OPENUSD:BOOL=ON -Dpxr_DIR=${PREFIX} ${CMAKE_ARGS} -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${RECIPE_DIR}/fetchcontent_to_find_package_provider.cmake"
python -m pip install --no-deps --no-build-isolation -vv mujoco_usd-*.tar.gz
