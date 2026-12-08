:: See build_studio.sh
set "CC=clang-cl.exe"
set "CXX=clang-cl.exe"
set CMAKE_GENERATOR=Ninja
set CMAKE_GENERATOR_PLATFORM=
set CMAKE_GENERATOR_TOOLSET=

set "TP=%SRC_DIR:\=/%/third_party"

cmake -G "Ninja" -S %SRC_DIR% -B build_studio ^
    -DCMAKE_INSTALL_PREFIX=%LIBRARY_PREFIX% ^
    -DCMAKE_PREFIX_PATH=%LIBRARY_PREFIX% ^
    -DCMAKE_BUILD_TYPE=Release ^
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 ^
    -DBUILD_SHARED_LIBS:BOOL=ON ^
    -DBUILD_TESTING:BOOL=OFF ^
    -DMUJOCO_BUILD_TESTS:BOOL=OFF ^
    -DMUJOCO_BUILD_SIMULATE:BOOL=OFF ^
    -DMUJOCO_BUILD_EXAMPLES:BOOL=OFF ^
    -DMUJOCO_BUILD_STUDIO:BOOL=ON ^
    -DMUJOCO_USE_FILAMENT:BOOL=ON ^
    -DMUJOCO_ENABLE_RPATH:BOOL=OFF ^
    -DMUJOCO_ENABLE_AVX:BOOL=OFF ^
    -DMUJOCO_ENABLE_AVX_INTRINSICS:BOOL=OFF ^
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION:BOOL=OFF ^
    -DMUJOCO_STUDIO_ASSETS_INSTALL_DIR=share/mujoco/studio ^
    -DFETCHCONTENT_SOURCE_DIR_MARCHINGCUBECPP=%TP%/marchingcubecpp ^
    -DFETCHCONTENT_SOURCE_DIR_DEAR_IMGUI=%TP%/dear_imgui ^
    -DFETCHCONTENT_SOURCE_DIR_IMPLOT=%TP%/implot ^
    -DFETCHCONTENT_SOURCE_DIR_ATKINSON_HYPERLEGIBLE_MONO=%TP%/atkinson_hyperlegible_mono ^
    -DFETCHCONTENT_SOURCE_DIR_ATKINSON_HYPERLEGIBLE_NEXT=%TP%/atkinson_hyperlegible_next ^
    -DFETCHCONTENT_SOURCE_DIR_FONT_AWESOME=%TP%/font_awesome ^
    -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=%RECIPE_DIR%\fetchcontent_to_find_package_provider.cmake ^
    -DCMAKE_PROJECT_mujoco_INCLUDE=%RECIPE_DIR%\conda_studio_deps.cmake
if errorlevel 1 exit 1
cmake --build build_studio --config Release --target mujoco_studio mujoco_studio_assets
if errorlevel 1 exit 1
cmake --install build_studio --config Release --component studio
if errorlevel 1 exit 1

python %RECIPE_DIR%\make_studio_sdk.py build_studio %SRC_DIR% %PREFIX% %SRC_DIR%\studio_sdk
if errorlevel 1 exit 1

cd %SRC_DIR%\python\studio
bash -xe make_sdist.sh
if errorlevel 1 exit 1
if exist %SRC_DIR%\tempbuilddir rmdir /s /q %SRC_DIR%\tempbuilddir
mkdir %SRC_DIR%\tempbuilddir
set TEMP=%SRC_DIR%\tempbuilddir
cd dist
set MUJOCO_PATH=%SRC_DIR%\studio_sdk
set "MUJOCO_CMAKE_ARGS=-DMUJOCO_PYTHON_USE_SYSTEM_PYBIND11:BOOL=ON -DCMAKE_FIND_PACKAGE_TARGETS_GLOBAL:BOOL=ON -DCMAKE_PREFIX_PATH=%LIBRARY_PREFIX% -DCMAKE_CXX_STANDARD_INCLUDE_DIRECTORIES=%LIBRARY_INC:\=/% %CMAKE_ARGS% -DMUJOCO_INCLUDE=%SRC_DIR:\=/%/studio_sdk/include -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=%RECIPE_DIR%\fetchcontent_to_find_package_provider.cmake"
python -m pip install --no-deps --no-build-isolation -vv mujoco_studio-%PKG_VERSION%.tar.gz
if errorlevel 1 exit 1
