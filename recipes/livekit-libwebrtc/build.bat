@echo on

:: The same steps as build.sh, that has the explanations. Different here:
:: * libvpx is the bundled one, conda-forge does not have it for Windows
:: * the exported symbols are listed in a .def file, see gen_def.py

:: --- toolchain -------------------------------------------------------------------
:: use the installed Visual Studio, not the one that Google employees download
set DEPOT_TOOLS_WIN_TOOLCHAIN=0
set GYP_MSVS_VERSION=2022
set "GYP_MSVS_OVERRIDE_PATH=%VSINSTALLDIR:~0,-1%"
set "vs2022_install=%GYP_MSVS_OVERRIDE_PATH%"
:: GN ignores INCLUDE. clang-cl appends the options in _CL_ to its command line.
:: ABSL_BUILD_DLL: export also what is marked with ABSL_DLL
set "_CL_=-DABSL_BUILD_DLL -imsvc%LIBRARY_INC%"
set "clang=%BUILD_PREFIX:\=/%/Library"
for /f "tokens=1 delims=." %%v in ('clang -dumpversion') do set "version=%%v"

:: --- sources ---------------------------------------------------------------------
echo generate_location_tags = true> build\config\gclient_args.gni
echo 0 > build\util\LASTCHANGE.committime
mkdir third_party\ffmpeg
type nul > third_party\ffmpeg\BUILD.gn
python build\linux\unbundle\replace_gn_files.py --system-libraries ^
  dav1d ffmpeg libaom libjpeg openh264 opus zlib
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
  echo rtc_enable_symbol_export=true
  echo rtc_include_tests=false
  echo rtc_build_tools=false
  echo rtc_build_examples=false
  echo rtc_enable_protobuf=false
  echo rtc_libvpx_build_vp9=true
  echo enable_libaom=true
  echo rtc_use_h264=true
  echo rtc_use_h265=true
) > out\args.gn
gn gen out --script-executable="%BUILD_PREFIX%\python.exe"
if errorlevel 1 exit /b 1
ninja -C out -t inputs :default | findstr /r "^gen.*\.h$" > headers.txt
python -c "import subprocess; subprocess.check_call(['ninja', '-C', 'out'] + open('headers.txt').read().split())"
if errorlevel 1 exit /b 1
ninja -C out -j%CPU_COUNT% -k 0 :default
if errorlevel 1 exit /b 1

:: --- shared library --------------------------------------------------------------
python "%RECIPE_DIR%\gen_def.py" out exports.def
if errorlevel 1 exit /b 1
set "dll=livekit-webrtc-%milestone%.dll"
lld-link /NOLOGO /DLL /OUT:%dll% /IMPLIB:livekit-webrtc.lib /DEF:exports.def ^
  /WHOLEARCHIVE:out\obj\webrtc.lib /OPT:REF /OPT:ICF ^
  "%clang%/lib/clang/%version%/lib/windows/clang_rt.builtins-x86_64.lib" ^
  aom.lib avcodec.lib avutil.lib dav1d.lib jpeg.lib openh264.lib opus.lib zlib.lib ^
  advapi32.lib amstrmid.lib bcrypt.lib crypt32.lib d3d11.lib dbghelp.lib dmoguids.lib ^
  dwmapi.lib dxgi.lib gdi32.lib iphlpapi.lib msdmo.lib ole32.lib oleaut32.lib ^
  runtimeobject.lib secur32.lib shcore.lib shell32.lib shlwapi.lib strmiids.lib user32.lib ^
  userenv.lib uuid.lib winmm.lib wmcodecdspuuid.lib ws2_32.lib
if errorlevel 1 exit /b 1

:: --- install ---------------------------------------------------------------------
copy %dll% "%LIBRARY_BIN%\"
if errorlevel 1 exit /b 1
set "dest=%LIBRARY_LIB%\livekit-libwebrtc"
mkdir "%dest%\lib" "%dest%\include"
copy livekit-webrtc.lib "%dest%\lib\"
if errorlevel 1 exit /b 1
:: the users of the library import the symbols that it exports
python -c "import sys; [open(sys.argv[1] + '/' + p.split('/')[-1], 'w').write(open(p).read().replace('-DWEBRTC_LIBRARY_IMPL', '-DABSL_CONSUME_DLL')) for p in ('out/obj/webrtc.ninja', 'out/obj/modules/desktop_capture/desktop_capture.ninja')]" "%dest%"
if errorlevel 1 exit /b 1
copy out\args.gn "%dest%\"
copy LICENSE "%dest%\LICENSE.md"
for %%d in (
  api audio call common_audio common_video logging media modules net p2p pc rtc_base
  sdk stats system_wrappers video
  third_party\abseil-cpp\absl third_party\libyuv\include third_party\boringssl\src\include
  third_party\perfetto\include
) do (
  robocopy %%d "%dest%\include\%%d" *.h *.inc /S /XD test android /NFL /NDL /NJH /NJS
  if errorlevel 8 exit /b 1
)
:: robocopy returns 1 when it has copied files
exit /b 0
