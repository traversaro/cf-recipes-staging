@echo on
setlocal EnableDelayedExpansion

:: - Uno's C API has no dllexport annotations, so export all symbols.
:: - conda-forge's Windows mumps-seq has no separate mpiseq library (the MPI
::   stubs live in mumps_common); without MUMPS_MPISEQ_LIBRARY Uno assumes
::   parallel MUMPS and looks for MPI, so point it at mumps_common.
:: - libspral is not available on win-64.
:: - OpenMP is optional in Uno; with the Fortran language enabled, FindOpenMP
::   also requires OpenMP for flang, which is not detected.
:: - C/C++ are compiled with clang-cl (MSVC ABI): MSVC v143 rejects parts of
::   Uno 2.9.3 (alternative operator tokens without /permissive-, and a fold
::   expression in BlockSystem.hpp even with it).
set "CC=clang-cl.exe"
set "CXX=clang-cl.exe"

cmake -S . -B build -G Ninja %CMAKE_ARGS% ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DBUILD_SHARED_LIBS=ON ^
  -DBUILD_STATIC_LIBS=OFF ^
  -DCMAKE_WINDOWS_EXPORT_ALL_SYMBOLS=ON ^
  -DENABLE_TESTS=OFF ^
  -DUSE_OPENMP=OFF ^
  -DHSL_RUNTIME_LOADING=ON ^
  -DHIGHS="%LIBRARY_LIB%\highs.lib" ^
  -DHIGHS_INCLUDE_DIR="%LIBRARY_INC%\highs" ^
  -DMUMPS_INCLUDE_DIR="%LIBRARY_INC%" ^
  -DMUMPS_LIBRARY="%LIBRARY_LIB%\dmumps.lib" ^
  -DMUMPS_COMMON_LIBRARY="%LIBRARY_LIB%\mumps_common.lib" ^
  -DMUMPS_PORD_LIBRARY="%LIBRARY_LIB%\pord.lib" ^
  -DMUMPS_MPISEQ_LIBRARY="%LIBRARY_LIB%\mumps_common.lib" ^
  -DMETIS_LIBRARY="%LIBRARY_LIB%\metis.lib" ^
  -DMETIS_INCLUDE_DIR="%LIBRARY_INC%" ^
  -DMETIS_INCLUDE_DIRS="%LIBRARY_INC%" ^
  -DSPRAL:FILEPATH=SPRAL-NOTFOUND ^
  -DBQPD:FILEPATH=BQPD-NOTFOUND ^
  -DAMPLSOLVER:FILEPATH=AMPLSOLVER-NOTFOUND
if errorlevel 1 exit 1

cmake --build build --parallel %CPU_COUNT%
if errorlevel 1 exit 1

cmake --install build
if errorlevel 1 exit 1
