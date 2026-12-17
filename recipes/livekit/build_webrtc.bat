@echo on

:: Build webrtc.lib from source: build_webrtc.bat SOURCE_DIR OUTPUT_DIR
:: The same steps as build_webrtc.sh, that has the explanations. The only difference is
:: that libvpx is the bundled one, conda-forge does not have it for Windows.
setlocal
set "source_dir=%~1"
set "dest=%~2"
cd /d "%source_dir%"

:: --- toolchain -------------------------------------------------------------------
:: use the installed Visual Studio, not the one that Google employees download
set DEPOT_TOOLS_WIN_TOOLCHAIN=0
set GYP_MSVS_VERSION=2022
set "GYP_MSVS_OVERRIDE_PATH=%VSINSTALLDIR:~0,-1%"
set "vs2022_install=%GYP_MSVS_OVERRIDE_PATH%"
:: GN ignores INCLUDE. clang-cl appends the options in _CL_ to its command line.
set "_CL_=-imsvc%LIBRARY_INC%"
set "clang=%BUILD_PREFIX:\=/%/Library"
for /f "tokens=1 delims=." %%v in ('clang -dumpversion') do set "version=%%v"

:: --- sources ---------------------------------------------------------------------
echo generate_location_tags = true> build\config\gclient_args.gni
:: this ends up in the header of executables, where it has to be positive
echo 1700000000 > build\util\LASTCHANGE.committime
mkdir third_party\ffmpeg
type nul > third_party\ffmpeg\BUILD.gn
python build\linux\unbundle\replace_gn_files.py --system-libraries ^
  dav1d ffmpeg libaom libjpeg openh264 opus
if errorlevel 1 exit /b 1

:: --- configure and build ---------------------------------------------------------
mkdir out
(
  echo is_debug=false
  echo symbol_level=0
  echo treat_warnings_as_errors=false
  echo target_os="win"
  echo target_cpu="x64"
  echo is_clang=true
  echo clang_base_path="%clang%"
  echo clang_version="%version%"
  echo clang_use_chrome_plugins=false
  echo use_custom_libcxx=false
  echo use_custom_libcxx_for_host=false
  echo use_clang_modules=false
  echo use_llvm_libatomic=false
  echo use_siso=false
  echo use_dummy_lastchange=true
  echo enable_rust=false
  echo rtc_rust=false
  echo is_component_build=false
  echo use_rtti=true
  echo enable_iterator_debugging=false
  echo rtc_include_tests=false
  echo rtc_build_tools=false
  echo rtc_build_examples=false
  echo rtc_enable_protobuf=false
  echo rtc_libvpx_build_vp9=true
  echo enable_libaom=true
  echo rtc_use_h264=true
  echo rtc_use_h265=true
  echo libyuv_disable_jpeg=true
) > out\args.gn
gn gen out --script-executable="%BUILD_PREFIX%\python.exe"
if errorlevel 1 exit /b 1
ninja -C out -t inputs :default | findstr /r "^gen.*\.h$" > headers.txt
python -c "import subprocess; subprocess.check_call(['ninja', '-C', 'out'] + open('headers.txt').read().split())"
if errorlevel 1 exit /b 1
ninja -C out -j%CPU_COUNT% :default
if errorlevel 1 exit /b 1

:: --- install ---------------------------------------------------------------------
mkdir "%dest%\lib"
copy out\obj\webrtc.lib "%dest%\lib\"
if errorlevel 1 exit /b 1
copy out\obj\webrtc.ninja "%dest%\"
copy out\obj\modules\desktop_capture\desktop_capture.ninja "%dest%\"
copy out\args.gn "%dest%\"
copy LICENSE "%dest%\LICENSE.md"
mklink /J "%dest%\include" "%source_dir%"
if errorlevel 1 exit /b 1
