@echo on

copy lfs\welcome.wav data\
if errorlevel 1 exit /b 1

set "LK_CUSTOM_WEBRTC=%SRC_DIR%\libwebrtc"
call "%RECIPE_DIR%\build_webrtc.bat" "%SRC_DIR%\webrtc" "%LK_CUSTOM_WEBRTC%"
if errorlevel 1 exit /b 1

set "PKG_CONFIG_PATH=%LIBRARY_LIB%\pkgconfig"
:: bindgen, for yuv-sys
set "LIBCLANG_PATH=%BUILD_PREFIX%\Library\bin"
:: see variants.yaml
set CC_x86_64_pc_windows_msvc=clang-cl
set CXX_x86_64_pc_windows_msvc=clang-cl
:: CMakeLists.txt expects the library in target\release on Windows
set CARGO_BUILD_TARGET=
:: the bundled copy, see patches/rust-0002
del /s /q client-sdk-rust\soxr-sys\src\*.c client-sdk-rust\soxr-sys\src\*.h

cmake %CMAKE_ARGS% -S . -B build -G Ninja ^
  -DLIVEKIT_VERSION="%PKG_VERSION%" ^
  -DLIVEKIT_USE_SYSTEM_DEPS=ON ^
  -DLIVEKIT_BUILD_TESTS=ON
if errorlevel 1 exit /b 1
cmake --build build
if errorlevel 1 exit /b 1

:: the same tests as build.sh, that has the explanations
build\bin\livekit_unit_tests
if errorlevel 1 exit /b 1
python "%RECIPE_DIR%\tests\with_livekit_server.py" build\bin\livekit_integration_tests ^
  --gtest_filter=-PlatformAudioIntegrationTest.*:DataTrackE2ETest.DefineDuplicateSchemaFails:RoomTest.ServerDeletedRoomDisconnectsAndTearsDownLocally
if errorlevel 1 exit /b 1

cmake --install build
if errorlevel 1 exit /b 1
cd client-sdk-rust
cargo-bundle-licenses --format yaml --output THIRDPARTY.yml
if errorlevel 1 exit /b 1
