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
:: MSVC fails with long paths
set "CARGO_TARGET_DIR=%SRC_DIR%\t"
:: the bundled copy, see patches/rust-0002
del /s /q client-sdk-rust\soxr-sys\src\*.c client-sdk-rust\soxr-sys\src\*.h

cargo install --locked --path uniffi-bindgen-cpp\bindgen --root tools
if errorlevel 1 exit /b 1
cmake %CMAKE_ARGS% -S . -B build -G Ninja ^
  -DLIVEKIT_VERSION="%PKG_VERSION%" ^
  -DLIVEKIT_USE_SYSTEM_DEPS=ON ^
  -DLIVEKIT_UNIFFI_BINDGEN_CPP="%SRC_DIR:\=/%/tools/bin/uniffi-bindgen-cpp.exe" ^
  -DRUST_TARGET_TRIPLE="%CARGO_BUILD_TARGET%" ^
  -DLIVEKIT_BUILD_TESTS=ON
if errorlevel 1 exit /b 1
cmake --build build
if errorlevel 1 exit /b 1

:: The same tests as build.sh, that has the explanations.
:: PATH: the build environment has another version of abseil_dll.dll. A program that cannot
:: load its DLLs has a negative exit code, that `if errorlevel 1` ignores.
setlocal
set "PATH=%LIBRARY_BIN%;%PATH%"
build\bin\livekit_unit_tests
if %errorlevel% neq 0 exit /b 1
python "%RECIPE_DIR%\tests\with_livekit_server.py" build\bin\livekit_integration_tests ^
  --gtest_filter=-PlatformAudioIntegrationTest.*:DataTrackE2ETest.DefineDuplicateSchemaFails:RoomTest.ServerDeletedRoomDisconnectsAndTearsDownLocally:*.PublishesAndReceivesFramesEndToEnd/MultiPacket
if %errorlevel% neq 0 exit /b 1
endlocal

cmake --install build
if errorlevel 1 exit /b 1
cd client-sdk-rust
cargo-bundle-licenses --format yaml --output THIRDPARTY.yml
if errorlevel 1 exit /b 1
