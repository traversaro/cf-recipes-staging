#!/bin/bash
set -euxo pipefail

if [[ "${target_platform}" == osx-* ]]; then
    # See https://conda-forge.org/docs/maintainer/knowledge_base.html#newer-c-features-with-old-sdk
    CXXFLAGS="${CXXFLAGS} -D_LIBCPP_DISABLE_AVAILABILITY"
fi

cd "${SRC_DIR}/python"
# Workaround for missing pxr import https://github.com/conda-forge/mujoco-feedstock/pull/62
rm -f ./mujoco/usd/exporter_test.py
# Generates dist/mujoco_core-<version>.tar.gz (MuJoCo >= 4: the core bindings are
# the `mujoco-core` distribution, Studio and USD are separate distributions)
bash -xe make_sdist.sh
cd dist
export MUJOCO_PATH="${PREFIX}"
export MUJOCO_PLUGIN_PATH="${PREFIX}/bin/mujoco_plugin"
export MUJOCO_CMAKE_ARGS="-DMUJOCO_PYTHON_BUILD_CORE:BOOL=ON -DMUJOCO_PYTHON_BUILD_STUDIO:BOOL=OFF -DMUJOCO_PYTHON_BUILD_USD:BOOL=OFF -DMUJOCO_PYTHON_USE_SYSTEM_PYBIND11:BOOL=ON -DMUJOCO_SIMULATE_USE_SYSTEM_MUJOCO:BOOL=ON -DMUJOCO_SIMULATE_USE_SYSTEM_GLFW:BOOL=ON ${CMAKE_ARGS} -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=${RECIPE_DIR}/fetchcontent_to_find_package_provider.cmake"
python -m pip install --no-deps --no-build-isolation -vv mujoco_core-*.tar.gz
