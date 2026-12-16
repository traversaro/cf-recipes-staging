#!/usr/bin/env bash
set -euxo pipefail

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
clang="${SRC_DIR}/clang"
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
unbundle=(dav1d ffmpeg libaom libjpeg libvpx openh264 opus zlib)
mkdir third_party/ffmpeg && touch third_party/ffmpeg/BUILD.gn  # a separate repository
python build/linux/unbundle/replace_gn_files.py --system-libraries "${unbundle[@]}"
export PKG_CONFIG_PATH="${PREFIX}/lib/pkgconfig:${PREFIX}/share/pkgconfig"

# --- configure and build ----------------------------------------------------
# The options of webrtc-sys/libwebrtc/build_<os>.sh, except for
# * the toolchain and the system libraries
# * rtc_system_openh264: not set, the system library already replaces the bundled one
# * use_custom_libcxx: upstream uses Chromium's libc++ because its static library is
#   linked with any version of libstdc++; here both sides use the same one
# * Rust, that upstream does not link in the library either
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
"
if [[ "${os}" == linux ]]; then
  args+=" use_sysroot=false use_llvm_libatomic=false rtc_use_pipewire=true rtc_use_x11=true"
else
  args+=" mac_deployment_target=\"${MACOSX_DEPLOYMENT_TARGET}\" rtc_include_dav1d_in_internal_decoder_factory=true"
fi
gn gen out --script-executable="${BUILD_PREFIX}/bin/python" --args="${args}"
# The GN files miss dependencies on generated headers: generate all of them first
ninja -C out -j"${CPU_COUNT}" $(ninja -C out -t inputs :default | grep -E '^gen/.*\.h$')
ninja -C out -j"${CPU_COUNT}" :default

# --- shared library -------------------------------------------------------------
# Upstream only has a static library, linked here as a whole
symbols="${RECIPE_DIR}/exported_symbols.txt"
grep -v '^#' "${symbols}" > exported.txt
# the functions of libyuv that the SDKs call have C names
[[ "${os}" == linux ]] && prefix="" || prefix=_
"${clang}/bin/llvm-nm" --defined-only --extern-only --format=just-symbols out/obj/third_party/libyuv/libyuv_internal/*.o \
  | sed -n -E "s/^${prefix}([A-Z][A-Za-z0-9]+)$/\1/p" | sort -u >> exported.txt
libs=(-laom -lavcodec -lavutil -ldav1d -ljpeg -lopenh264 -lopus -lvpx -lz)
if [[ "${os}" == linux ]]; then
  lib="liblivekit-webrtc.so.${milestone}" link=liblivekit-webrtc.so
  { echo "{ global:"; sed 's/$/;/' exported.txt; echo "local: *; };"; } > exported.map
  libs+=(-lX11 -lXcomposite -lXdamage -lXext -lXfixes -lXrandr -lXtst
         -ldrm -lgbm -lgio-2.0 -lgobject-2.0 -lglib-2.0 -ldl -lpthread -lrt -lm)
  # not linked, loaded when used: libasound, libpulse, libpipewire, libEGL, libGL
  "${clang}/bin/clang++" -shared -fuse-ld=lld -o "${lib}" -Wl,-soname,"${lib}" \
    -Wl,--whole-archive out/obj/libwebrtc.a -Wl,--no-whole-archive \
    -Wl,--version-script=exported.map -Wl,-z,defs -Wl,--gc-sections -Wl,--as-needed \
    -Wl,-rpath,"${PREFIX}/lib" -Wl,-rpath-link,"${PREFIX}/lib" "${libs[@]}"
else
  lib="liblivekit-webrtc.${milestone}.dylib" link=liblivekit-webrtc.dylib
  sed 's/^/_/' exported.txt > exported.list
  frameworks=(AppKit ApplicationServices AudioToolbox AVFoundation CoreAudio CoreFoundation
              CoreGraphics CoreMedia CoreVideo Foundation IOKit IOSurface Metal MetalKit
              OpenGL QuartzCore ScreenCaptureKit Security VideoToolbox)
  "${clang}/bin/clang++" -dynamiclib -mmacosx-version-min="${MACOSX_DEPLOYMENT_TARGET}" \
    -isysroot "${CONDA_BUILD_SYSROOT}" -o "${lib}" -install_name "@rpath/${lib}" \
    -Wl,-force_load,out/obj/libwebrtc.a -ObjC -Wl,-exported_symbols_list,exported.list \
    -Wl,-dead_strip -Wl,-rpath,"${PREFIX}/lib" "${libs[@]}" "${frameworks[@]/#/-Wl,-framework,}"
fi

# --- install ----------------------------------------------------------------------
mkdir -p "${PREFIX}/lib"
install -m755 "${lib}" "${PREFIX}/lib/"
ln -s "${lib}" "${PREFIX}/lib/${link}"

# The layout that webrtc-sys expects in LK_CUSTOM_WEBRTC. It takes the preprocessor
# definitions from the .ninja files.
dest="${PREFIX}/lib/livekit-libwebrtc"
mkdir -p "${dest}/include"
install -m644 out/obj/webrtc.ninja out/obj/modules/desktop_capture/desktop_capture.ninja out/args.gn "${dest}/"
install -m644 LICENSE "${dest}/LICENSE.md"
mkdir "${dest}/lib"
ln -s "../../${link}" "${dest}/lib/${link}"
# Headers: not the whole tree, like upstream does, but what its C++ code can include
find api audio call common_audio common_video logging media modules net p2p pc rtc_base \
    sdk stats system_wrappers video \
    third_party/abseil-cpp/absl third_party/libyuv/include third_party/boringssl/src/include \
    third_party/perfetto/include \
    \( -name '*.h' -o -name '*.inc' \) ! -path '*/test/*' ! -path 'sdk/android/*' > headers.txt
tar cf - -T headers.txt | tar xf - -C "${dest}/include"
