#!/usr/bin/env bash
set -euxo pipefail

# Optional subproblem solvers are passed explicitly (Uno uses find_library with
# generic names that do not match the conda-forge sequential MUMPS layout).
SOLVER_ARGS=(
  # HiGHS: QP solver (convex QPs only) and LP solver
  -DHIGHS="${PREFIX}/lib/libhighs${SHLIB_EXT}"
  -DHIGHS_INCLUDE_DIR="${PREFIX}/include/highs"
  # MUMPS (sequential) + METIS: sparse symmetric indefinite linear solver
  -DMUMPS_INCLUDE_DIR="${PREFIX}/include"
  -DMUMPS_LIBRARY="${PREFIX}/lib/libdmumps_seq${SHLIB_EXT}"
  -DMUMPS_COMMON_LIBRARY="${PREFIX}/lib/libmumps_common_seq${SHLIB_EXT}"
  -DMUMPS_PORD_LIBRARY="${PREFIX}/lib/libpord_seq${SHLIB_EXT}"
  -DMUMPS_MPISEQ_LIBRARY="${PREFIX}/lib/libmpiseq_seq${SHLIB_EXT}"
  -DMETIS_LIBRARY="${PREFIX}/lib/libmetis${SHLIB_EXT}"
  -DMETIS_INCLUDE_DIR="${PREFIX}/include"
  -DMETIS_INCLUDE_DIRS="${PREFIX}/include"
  # BQPD is not (yet) redistributed on conda-forge, see cvanaret/Uno#600
  -DBQPD:FILEPATH=BQPD-NOTFOUND
  # AMPL executable is out of scope for the library package
  -DAMPLSOLVER:FILEPATH=AMPLSOLVER-NOTFOUND
)

# SPRAL SSIDS (alternative sparse symmetric indefinite solver): libspral is Linux-only on conda-forge
if [[ "${target_platform}" == linux-* ]]; then
  SOLVER_ARGS+=(-DSPRAL="${PREFIX}/lib/libspral${SHLIB_EXT}" -DSPRAL_INCLUDE_DIR="${PREFIX}/include")
else
  SOLVER_ARGS+=(-DSPRAL:FILEPATH=SPRAL-NOTFOUND)
fi

cmake -S . -B build -G Ninja ${CMAKE_ARGS} \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=ON \
  -DBUILD_STATIC_LIBS=OFF \
  -DENABLE_TESTS=OFF \
  -DUSE_OPENMP=ON \
  -DHSL_RUNTIME_LOADING=ON \
  "${SOLVER_ARGS[@]}"

cmake --build build --parallel "${CPU_COUNT}"
cmake --install build
