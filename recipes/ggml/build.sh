#!/usr/bin/env bash
set -euxo pipefail

# Hotfix for https://github.com/NVIDIA/cccl/issues/4967 (CUDA 12.x only, fixed in cccl >= 3.0 / CUDA >= 13)
if [[ "${CF_CUDA_MAJOR:-None}" == "12" && "${target_platform}" == linux-* ]]; then
  case "${target_platform}-${ARM_VARIANT_TYPE:-None}" in
    linux-64-*)          CCCL_TARGET=x86_64-linux ;;
    linux-aarch64-sbsa)  CCCL_TARGET=sbsa-linux ;;
    linux-aarch64-tegra) CCCL_TARGET=aarch64-linux ;;
  esac
  patch -p1 -d "${PREFIX}/targets/${CCCL_TARGET}" -i "${RECIPE_DIR}/cuda12_cccl_arch_all.patch"
fi

GGML_ARGS=(
  -DBUILD_SHARED_LIBS=ON
  -DGGML_BUILD_TESTS=OFF
  -DGGML_BUILD_EXAMPLES=OFF
  # Backends are dynamically loaded modules, so that each one can be shipped in
  # its own package and the best CPU variant is selected at runtime.
  -DGGML_BACKEND_DL=ON
  -DGGML_NATIVE=OFF
  -DGGML_CPU_ALL_VARIANTS=ON
  # Do NOT set GGML_BACKEND_DIR: it would bake the (placeholder) build prefix into
  # libggml as a string literal, which breaks after relocation. Backends are
  # installed next to libggml and found relative to it (patch 0002).
  -DGGML_BLAS="${GGML_BLAS}"
  -DGGML_VULKAN="${GGML_VULKAN}"
  -DGGML_METAL="${GGML_METAL}"
  -DGGML_CUDA="${GGML_CUDA}"
)

if [[ -n "${GGML_BLAS_VENDOR:-}" ]]; then
  GGML_ARGS+=(-DGGML_BLAS_VENDOR="${GGML_BLAS_VENDOR}")
fi

if [[ "${GGML_CUDA}" == "ON" ]]; then
  GGML_ARGS+=(-DCMAKE_CUDA_ARCHITECTURES="${CUDAARCHS}")
fi

if [[ "${build_platform}" != "${target_platform}" && "${GGML_VULKAN}" == "ON" ]]; then
  # vulkan-shaders-gen runs on the build machine
  GGML_ARGS+=(-DHOST_C_COMPILER="${CC_FOR_BUILD}" -DHOST_CXX_COMPILER="${CXX_FOR_BUILD}")
fi

cmake -S . -B build -G Ninja ${CMAKE_ARGS} "${GGML_ARGS[@]}"
cmake --build build
cmake --install build

# Intentional discards, kept explicit so that a new upstream file is never dropped silently
rm -fv "${PREFIX}"/lib/libkleidiai.a
