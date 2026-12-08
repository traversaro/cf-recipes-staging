@echo on
setlocal EnableDelayedExpansion

set "GGML_ARGS=-DBUILD_SHARED_LIBS=ON -DGGML_BUILD_TESTS=OFF -DGGML_BUILD_EXAMPLES=OFF"
rem Dynamically loaded backends, runtime CPU ISA dispatch; no GGML_BACKEND_DIR (see build.sh)
set "GGML_ARGS=%GGML_ARGS% -DGGML_BACKEND_DL=ON -DGGML_NATIVE=OFF -DGGML_CPU_ALL_VARIANTS=ON"
set "GGML_ARGS=%GGML_ARGS% -DGGML_BLAS=%GGML_BLAS% -DGGML_VULKAN=%GGML_VULKAN% -DGGML_CUDA=%GGML_CUDA%"

if not "%GGML_BLAS_VENDOR%"=="" set "GGML_ARGS=%GGML_ARGS% -DGGML_BLAS_VENDOR=%GGML_BLAS_VENDOR%"

if "%GGML_CUDA%"=="ON" (
  set "GGML_ARGS=!GGML_ARGS! -DCMAKE_CUDA_ARCHITECTURES=%CUDAARCHS%"
  rem Silence NVCC warnings to keep CI logs small enough for the runner disk
  set "NVCC_APPEND_FLAGS=-w"
)

cmake -S . -B build -G Ninja %CMAKE_ARGS% %GGML_ARGS%
if errorlevel 1 exit 1
cmake --build build
if errorlevel 1 exit 1
cmake --install build
if errorlevel 1 exit 1
