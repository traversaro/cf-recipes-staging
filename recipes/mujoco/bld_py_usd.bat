set "CC=clang-cl.exe"
set "CXX=clang-cl.exe"
set CMAKE_GENERATOR=Ninja
set CMAKE_GENERATOR_PLATFORM=
set CMAKE_GENERATOR_TOOLSET=

cd %SRC_DIR%\python\usd
bash -xe make_sdist.sh
if errorlevel 1 exit 1
if exist %SRC_DIR%\tempbuilddir rmdir /s /q %SRC_DIR%\tempbuilddir
mkdir %SRC_DIR%\tempbuilddir
set TEMP=%SRC_DIR%\tempbuilddir
cd dist
set MUJOCO_PATH=%PREFIX%\Library
set MUJOCO_PLUGIN_PATH=%MUJOCO_PATH%\bin\mujoco_plugin
set MUJOCO_USD_BUNDLE_LIBRARIES=0
set "MUJOCO_CMAKE_ARGS=-DMUJOCO_USD_SYSTEM_OPENUSD:BOOL=ON -Dpxr_DIR=%PREFIX% -DCMAKE_FIND_PACKAGE_TARGETS_GLOBAL:BOOL=ON %CMAKE_ARGS% -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=%RECIPE_DIR%\fetchcontent_to_find_package_provider.cmake"
python -m pip install --no-deps --no-build-isolation -vv mujoco_usd-%PKG_VERSION%.tar.gz
if errorlevel 1 exit 1
