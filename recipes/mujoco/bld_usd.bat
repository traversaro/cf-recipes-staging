set "CC=clang-cl.exe"
set "CXX=clang-cl.exe"

for /f "delims=" %%i in ('python -c "import newton_usd_schemas, os; print(os.path.dirname(os.path.dirname(newton_usd_schemas.__file__)))"') do set "NEWTON_SCHEMAS_PARENT=%%i"

cmake -G "Ninja" -S %SRC_DIR% -B build_usd ^
    -DCMAKE_INSTALL_PREFIX=%SRC_DIR%\usd_stage ^
    -DCMAKE_PREFIX_PATH=%LIBRARY_PREFIX% ^
    -DCMAKE_BUILD_TYPE=Release ^
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 ^
    -DBUILD_SHARED_LIBS:BOOL=ON ^
    -DBUILD_TESTING:BOOL=OFF ^
    -DMUJOCO_BUILD_TESTS:BOOL=OFF ^
    -DMUJOCO_BUILD_SIMULATE:BOOL=OFF ^
    -DMUJOCO_BUILD_EXAMPLES:BOOL=OFF ^
    -DMUJOCO_BUILD_STUDIO:BOOL=OFF ^
    -DMUJOCO_USE_FILAMENT:BOOL=OFF ^
    -DMUJOCO_ENABLE_RPATH:BOOL=OFF ^
    -DMUJOCO_ENABLE_AVX:BOOL=OFF ^
    -DMUJOCO_ENABLE_AVX_INTRINSICS:BOOL=OFF ^
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION:BOOL=OFF ^
    -DMUJOCO_INSTALL_PLUGINS:BOOL=ON ^
    -DMUJOCO_WITH_USD:BOOL=ON ^
    -DMUJOCO_USD_SYSTEM_OPENUSD:BOOL=ON ^
    -Dpxr_DIR=%PREFIX% ^
    -DPython3_EXECUTABLE=%PYTHON% ^
    "-DFETCHCONTENT_SOURCE_DIR_NEWTON-USD-SCHEMAS=%NEWTON_SCHEMAS_PARENT%" ^
    -DFETCHCONTENT_SOURCE_DIR_MARCHINGCUBECPP=%SRC_DIR%/third_party/marchingcubecpp ^
    -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=%RECIPE_DIR%\fetchcontent_to_find_package_provider.cmake
if errorlevel 1 exit 1
cmake --build build_usd --config Release
if errorlevel 1 exit 1
cmake --install build_usd --config Release
if errorlevel 1 exit 1
python %RECIPE_DIR%\install_usd_files.py %SRC_DIR%\usd_stage %LIBRARY_PREFIX%
if errorlevel 1 exit 1
