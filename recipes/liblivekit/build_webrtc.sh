#!/usr/bin/env bash
# Build libwebrtc.a from source: build_webrtc.sh SOURCE_DIR OUTPUT_DIR
# OUTPUT_DIR gets the layout that webrtc-sys expects in LK_CUSTOM_WEBRTC.
set -euxo pipefail
source_dir=$1
dest=$2
cd "${source_dir}"

case "${target_platform}" in
  linux-64) os=linux cpu=x64 ;;
  linux-aarch64) os=linux cpu=arm64 ;;
  osx-64) os=mac cpu=x64 ;;
  osx-arm64) os=mac cpu=arm64 ;;
  *) echo "unsupported platform ${target_platform}"; exit 1 ;;
esac

# --- toolchain where the GN files expect it ---------------------------------
# GN ignores CFLAGS and LDFLAGS: let the compiler itself find the host environment.
# --no-default-config: conda-forge's clang++.cfg points at the environment of the compiler
clang="${source_dir}/clang"
version=$("${CC}" -dumpversion | cut -d. -f1)
mkdir -p "${clang}/bin" "${clang}/lib/clang/${version}/lib"
ln -s "${BUILD_PREFIX}/lib/clang/${version}/include" "${clang}/lib/clang/${version}/include"
for t in llvm-ar llvm-nm llvm-objcopy llvm-readelf llvm-strip lld ld.lld ld64.lld; do
  ln -s "${BUILD_PREFIX}/bin/${t}" "${clang}/bin/${t}"
done
if [[ "${os}" == linux ]]; then
  sysroot="--sysroot=${CONDA_BUILD_SYSROOT}"
  # the layout of Chromium's own Clang
  triple="$(uname -m)-unknown-linux-gnu"
  mkdir "${clang}/lib/clang/${version}/lib/${triple}"
  ln -s "${BUILD_PREFIX}/lib/clang/${version}/lib/linux/libclang_rt.builtins-$(uname -m).a" \
    "${clang}/lib/clang/${version}/lib/${triple}/libclang_rt.builtins.a"
else
  sysroot=  # GN passes -isysroot
  ln -s "${BUILD_PREFIX}/lib/clang/${version}/lib/darwin" "${clang}/lib/clang/${version}/lib/darwin"
fi
for t in clang clang++; do
  if [[ "${t}" == clang ]]; then compiler="${CC}"; else compiler="${CXX}"; fi
  cat > "${clang}/bin/${t}" <<EOF
#!/bin/sh
exec "$(command -v "${compiler}")" --no-default-config "\$@" ${sysroot} \\
  -isystem "${PREFIX}/include" -L"${PREFIX}/lib" -Wl,-rpath,"${PREFIX}/lib" \\
  -Wno-unused-command-line-argument
EOF
  chmod +x "${clang}/bin/${t}"
done

# --- sources -------------------------------------------------------------------
# Files that `gclient sync` writes
echo "generate_location_tags = true" > build/config/gclient_args.gni
echo 0 > build/util/LASTCHANGE.committime

# Replace the bundled libraries. Not replaced:
# * abseil-cpp: Chromium has no GN files for a system copy that cover what WebRTC uses
# * boringssl: WebRTC also uses functions that OpenSSL does not have
# * libsrtp: a fork; libyuv, perfetto, pffft, rnnoise: not on conda-forge
# * protobuf and zlib: only for protoc, that is used while compiling
# libjpeg is not used (see below), but GN reads its files; they are in another repository
unbundle=(dav1d ffmpeg libaom libjpeg libvpx openh264 opus)
mkdir third_party/ffmpeg && touch third_party/ffmpeg/BUILD.gn  # a separate repository
python build/linux/unbundle/replace_gn_files.py --system-libraries "${unbundle[@]}"
export PKG_CONFIG_PATH="${PREFIX}/lib/pkgconfig:${PREFIX}/share/pkgconfig"

# --- configure and build ----------------------------------------------------
# The options of webrtc-sys/libwebrtc/build_<os>.sh, except for
# * the toolchain and the system libraries
# * rtc_system_openh264: not set, the system library already replaces the bundled one
# * use_custom_libcxx: upstream uses Chromium's libc++ because its library is linked
#   with any version of libstdc++; here both sides use the same one
# * Rust, that upstream does not link in the library either
# * X11, PipeWire and JPEG: only used by the capture of screens and cameras, that
#   livekit-ffi does not offer. The linker would drop this code.
args="
  is_debug=false symbol_level=0 treat_warnings_as_errors=false
  target_os=\"${os}\" target_cpu=\"${cpu}\"
  is_clang=true clang_base_path=\"${clang}\" clang_version=\"${version}\"
  clang_use_chrome_plugins=false
  use_custom_libcxx=false use_custom_libcxx_for_host=false use_clang_modules=false
  use_siso=false use_dummy_lastchange=true
  enable_rust=false rtc_rust=false
  is_component_build=false use_rtti=true
  rtc_include_tests=false rtc_build_tools=false rtc_build_examples=false
  rtc_enable_protobuf=false
  rtc_libvpx_build_vp9=true enable_libaom=true
  rtc_use_h264=true rtc_use_h265=true
  libyuv_disable_jpeg=true
"
if [[ "${os}" == linux ]]; then
  args+=" use_sysroot=false use_llvm_libatomic=false rtc_use_pipewire=false rtc_use_x11=false"
else
  args+=" mac_deployment_target=\"${MACOSX_DEPLOYMENT_TARGET}\" rtc_include_dav1d_in_internal_decoder_factory=true"
fi
gn gen out --script-executable="${BUILD_PREFIX}/bin/python" --args="${args}"
# The GN files miss dependencies on generated headers: generate all of them first
ninja -C out -j"${CPU_COUNT}" $(ninja -C out -t inputs :default | grep -E '^gen/.*\.h$')
ninja -C out -j"${CPU_COUNT}" :default

# --- install ----------------------------------------------------------------------
mkdir -p "${dest}/lib"
cp out/obj/libwebrtc.a "${dest}/lib/"
# webrtc-sys takes the preprocessor definitions from webrtc.ninja and desktop_capture.ninja.
# Without X11 and PipeWire the second may not exist, and has no other definitions.
cp out/obj/webrtc.ninja out/args.gn "${dest}/"
cp out/obj/modules/desktop_capture/desktop_capture.ninja "${dest}/" || cp out/obj/webrtc.ninja "${dest}/desktop_capture.ninja"
cp LICENSE "${dest}/LICENSE.md"
ln -s "${source_dir}" "${dest}/include"
