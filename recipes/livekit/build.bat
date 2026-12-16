@echo on

copy fixtures\*.wav tests\rtc\fixtures\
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

pushd livekit-rtc\rust-sdks
:: the bundled copy, see patches/0002
del /s /q soxr-sys\src\*.c soxr-sys\src\*.h
cargo auditable build --locked --release --package livekit-ffi
if errorlevel 1 exit /b 1
cargo-bundle-licenses --format yaml --output THIRDPARTY.yml
if errorlevel 1 exit /b 1
copy "target\%CARGO_BUILD_TARGET%\release\livekit_ffi.dll" ..\livekit\rtc\resources\
if errorlevel 1 exit /b 1
popd

"%PYTHON%" -m pip install .\livekit-rtc -vv --no-deps --no-build-isolation
if errorlevel 1 exit /b 1
