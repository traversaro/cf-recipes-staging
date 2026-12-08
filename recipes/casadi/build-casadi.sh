#!/usr/bin/env bash
set -euxo pipefail

if [[ "${target_platform}" == osx-* ]]; then
  # See https://conda-forge.org/docs/maintainer/knowledge_base.html#newer-c-features-with-old-sdk
  CXXFLAGS="${CXXFLAGS} -D_LIBCPP_DISABLE_AVAILABILITY"
fi

if [[ "${target_platform}" == linux-* || "${target_platform}" == osx-* ]]; then
  WITH_FATROP=ON
else
  WITH_FATROP=OFF
fi

# The Python extension is built once against the Limited API (abi3) of
# python_min, using the SWIG wrapper pre-generated in the release archive.
# Passing PYTHON_INCLUDE_DIR skips CasADi's FindPython3 shim, which also
# avoids the cross-compilation workaround the 3.7.x recipe needed.
cmake -S "${SRC_DIR}" -B build -G Ninja ${CMAKE_ARGS} \
  -DCMAKE_BUILD_TYPE=Release \
  -DWITH_SELFCONTAINED=OFF \
  -DWITH_PYTHON=ON \
  -DWITH_PYTHON3=ON \
  -DWITH_PYTHON_LIMITED_API=ON \
  -DPYTHON_LIMITED_API_TARGET="${PYTHON_MIN}" \
  -DSWIG_IMPORT=ON \
  -DSWIG_EXPORT=OFF \
  -DPYTHON_PREFIX="${SP_DIR}" \
  -DPYTHON_EXECUTABLE="${PYTHON}" \
  -DPYTHON_INCLUDE_DIR="${PREFIX}/include/python${PY_VER}" \
  -DCASADI_PYTHON_PIP_METADATA_INSTALL=ON \
  -DCASADI_PYTHON_PIP_METADATA_INSTALLER:STRING=conda \
  -DWITH_EXAMPLES=OFF \
  -DWITH_THREAD=ON \
  -DWITH_JSON=OFF \
  -DWITH_LAPACK=ON \
  -DWITH_QPOASES=ON \
  -DWITH_TINYXML=ON \
  -DWITH_BUILD_TINYXML=OFF \
  -DWITH_IPOPT=ON \
  -DWITH_BUILD_IPOPT=OFF \
  -DWITH_OSQP=ON \
  -DWITH_BUILD_OSQP=OFF \
  -DWITH_PROXQP=ON \
  -DWITH_BUILD_PROXQP=OFF \
  -DWITH_FATROP=${WITH_FATROP} \
  -DWITH_BUILD_FATROP=OFF \
  -DWITH_MUMPS=ON \
  -DWITH_BUILD_MUMPS=OFF \
  -DWITH_UNO=ON \
  -DWITH_BUILD_UNO=OFF \
  -DUNO_ROOT="${PREFIX}" \
  -DWITH_ONNX=OFF \
  -DWITH_ONNX_RUNTIME=OFF \
  -DWITH_KNITRO=OFF -DWITH_MOCKUP_KNITRO=OFF \
  -DWITH_CPLEX=OFF -DWITH_MOCKUP_CPLEX=OFF \
  -DWITH_GUROBI=OFF -DWITH_MOCKUP_GUROBI=OFF \
  -DWITH_HSL=OFF -DWITH_MOCKUP_HSL=OFF \
  -DWITH_WORHP=OFF -DWITH_MOCKUP_WORHP=OFF \
  -DWITH_SNOPT=OFF -DWITH_MOCKUP_SNOPT=OFF \
  -DWITH_MOSEK=OFF -DWITH_MOCKUP_MOSEK=OFF \
  -DWITH_XPRESS=OFF -DWITH_MOCKUP_XPRESS=OFF \
  -DWITH_MADNLP=OFF -DWITH_MOCKUP_MADNLP=OFF \
  -DWITH_CONOPT=OFF -DWITH_MOCKUP_CONOPT=OFF

cmake --build build --parallel "${CPU_COUNT}"
cmake --install build

