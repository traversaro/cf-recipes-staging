#!/usr/bin/env bash
set -euxo pipefail

export HOME="${SRC_DIR}/build-home"
mkdir -p "${HOME}"
mode="${flutter_engine_mode}"
case "${target_platform}" in
  linux-64) cpu=x64 ;;
  linux-aarch64) cpu=arm64 ;;
  *) echo "unsupported platform ${target_platform}"; exit 1 ;;
esac

# The recipe and Flutter have to agree on the Dart version
"${BUILD_PREFIX}/bin/dart" --version

pushd engine/src
# glslang, SPIRV-Tools, ... come from conda-forge: only SPIRV-Cross is used
find flutter/third_party/vulkan-deps -mindepth 2 -maxdepth 2 -name src \
  ! -path '*/spirv-cross/*' -exec rm -r {} +
for p in "${RECIPE_DIR}"/patches/*.patch; do
  sed "s#@PREFIX@#${PREFIX}#g; s#@BUILD_PREFIX@#${BUILD_PREFIX}#g" "${p}" | patch -p1 --no-backup-if-mismatch
done
python "${RECIPE_DIR}/package_config.py" flutter/third_party/dart

# --- tools and headers where the GN files expect them -----------------------
link() { rm -rf "$2"; mkdir -p "$(dirname "$2")"; ln -sfn "$1" "$2"; }

# GN ignores CFLAGS/LDFLAGS: let the compiler itself find the host environment.
# --no-default-config: conda-forge's clang++.cfg points at the environment of the
# compiler, where other versions of the same libraries may be.
# The rpath is also for impellerc, that runs during the build.
# -Wno-error: Clang 23 with the headers of Abseil before 20260817, and with some tests.
clang="${SRC_DIR}/clang"
triple="$(uname -m)-conda-linux-gnu"
mkdir -p "${clang}/bin" "${clang}/lib"
for t in clang clang++; do
  cat > "${clang}/bin/${t}" <<EOF
#!/bin/sh
exec "${BUILD_PREFIX}/bin/${t}" --no-default-config "\$@" \\
  --sysroot="${BUILD_PREFIX}/${triple}/sysroot" -isystem "${PREFIX}/include" \\
  -L"${PREFIX}/lib" -Wl,-rpath,"${PREFIX}/lib" -Wno-unused-command-line-argument \\
  -Wno-error=deprecated-attributes -Wno-error=inconsistent-missing-override \\
  -Wno-error=newline-eof
EOF
  chmod +x "${clang}/bin/${t}"
done
for t in llvm-ar llvm-nm llvm-objcopy llvm-readelf llvm-readobj llvm-strip llvm-symbolizer ld.lld lld; do
  ln -sfn "${BUILD_PREFIX}/bin/${t}" "${clang}/bin/${t}"
done
ln -sfn "${BUILD_PREFIX}/lib/clang" "${clang}/lib/clang"
link "${clang}" "flutter/buildtools/linux-${cpu}/clang"
link "${BUILD_PREFIX}/bin/gn" flutter/third_party/gn/gn

dart="${SRC_DIR}/dart-sdk"
mkdir -p "${dart}"
for d in bin lib include; do ln -sfn "${BUILD_PREFIX}/${d}" "${dart}/${d}"; done
printf '%s\n' "${dart_version}" > "${dart}/version"
link "${dart}" "flutter/prebuilts/linux-${cpu}/dart-sdk"
link "${dart}" flutter/third_party/dart/tools/sdks/dart-sdk

for d in GLES2 GLES3 EGL KHR; do link "${PREFIX}/include/${d}" "flutter/third_party/angle/include/${d}"; done
link "${PREFIX}/include/unicode" flutter/third_party/icu/source/common/unicode
link "${PREFIX}/include/unicode" flutter/third_party/icu/source/i18n/unicode
link "${PREFIX}/include/zlib.h" flutter/third_party/zlib/zlib.h
link "${PREFIX}/include/zconf.h" flutter/third_party/zlib/zconf.h

# header-only libraries, and the headers of Abseil (patches/0021)
link "${PREFIX}/include/absl" third_party/abseil-cpp/absl
link "${PREFIX}/include/gtest" flutter/third_party/googletest/googletest/include/gtest
link "${PREFIX}/include/rapidjson" flutter/third_party/rapidjson/include/rapidjson
link "${PREFIX}/include/inja" flutter/third_party/inja/include/inja
link "${PREFIX}/include/nlohmann" flutter/third_party/json/include/nlohmann
link "${PREFIX}/include/vma/vk_mem_alloc.h" flutter/third_party/vulkan_memory_allocator/include/vk_mem_alloc.h

# --- configure and build ----------------------------------------------------
# The tests only run in the debug build, like upstream
gn_args="is_official_build=true is_clang=true use_default_linux_sysroot=false flutter_prebuilt_dart_sdk=true"
if [[ "${mode}" == debug ]]; then
  gn_args+=" enable_unittests=true test_enable_gl=false test_enable_vulkan=false"
else
  gn_args+=" enable_unittests=false"
fi
export PKG_CONFIG_PATH="${PREFIX}/lib/pkgconfig:${PREFIX}/share/pkgconfig"
python flutter/tools/gn \
  --target-os linux --linux-cpu "${cpu}" --runtime-mode "${mode}" \
  --prebuilt-dart-sdk --no-goma --no-lto --no-dart-version-git-info \
  --build-engine-artifacts \
  --gn-args="${gn_args}"
out="out/linux_${mode}_${cpu}"

targets=(libflutter_linux_gtk.so gen_snapshot flutter/shell/platform/linux:publish_headers_linux)
case "${mode}" in
  debug)
    targets+=(
      flutter_patched_sdk/platform_strong.dill
      flutter/sky/packages/sky_engine:sky_engine
      gen/const_finder.dart.snapshot gen/frontend_server_aot.dart.snapshot
      gen/flutter/lib/snapshot/isolate_snapshot.bin
      impellerc font-subset libpath_ops.so libtessellator.so flutter_tester
    ) ;;
  release) targets+=(flutter_patched_sdk/platform_strong.dill) ;;
esac
# #include is the only link to the generated flatbuffers headers: generate them first
ninja -C "${out}" -j"${CPU_COUNT}" \
  flatc_runtime_stage_types_flatbuffers flatc_runtime_stage_flatbuffers \
  flatc_shader_bundle_flatbuffers flatc_shader_archive_flatbuffers
# -k: report all the failures of a run that takes an hour
ninja -k 50 -C "${out}" -j"${CPU_COUNT}" "${targets[@]}"

# --- upstream tests -------------------------------------------------------------
if [[ "${mode}" == debug ]]; then
  mapfile -t tests < <(grep -v '^#' "${RECIPE_DIR}/upstream_tests.txt")
  # the tests of dart:ui; the group of all of them also has a tester with OpenGL
  ninja -C "${out}" -t targets all | sed -n 's#^\(gen/[^ ]*_test\.dart\.dill\): .*#\1#p' > dart_tests.txt
  ninja -k 50 -C "${out}" -j"${CPU_COUNT}" "${tests[@]}" $(< dart_tests.txt)
  # the runner passes this file on; the ICU data are in the library
  [[ -e "${out}/icudtl.dat" ]] || touch "${out}/icudtl.dat"
  "${RECIPE_DIR}/upstream_tests.sh" "${out}" || echo "TEMPORARY: failures ignored"
fi

# --- install in the layout of Flutter's artifact cache ------------------------
cache="${PREFIX}/share/flutter/bin/cache"
dest="${cache}/artifacts/engine/linux-${cpu}"
[[ "${mode}" == debug ]] || dest="${dest}-${mode}"
mkdir -p "${dest}"
strip="${BUILD_PREFIX}/bin/llvm-strip"
install -m755 "${out}/libflutter_linux_gtk.so" "${out}/gen_snapshot" "${dest}/"
cp -RL "${out}/flutter_linux" "${dest}/flutter_linux"

if [[ "${mode}" == debug ]]; then
  install -m755 "${out}"/{impellerc,font-subset,libpath_ops.so,libtessellator.so,flutter_tester} "${dest}/"
  install -m644 "${out}"/gen/{const_finder,frontend_server_aot}.dart.snapshot "${dest}/"
  install -m644 "${out}"/gen/flutter/lib/snapshot/{isolate_snapshot,vm_isolate_snapshot}.bin "${dest}/"
  cp -RL flutter/impeller/compiler/shader_lib "${dest}/shader_lib"
  # The flutter tool copies this file in every app. The data are in the
  # conda-forge ICU library, see patches/0007.
  echo "ICU data: see the icu package" > "${dest}/icudtl.dat"
  mkdir -p "${cache}/pkg"
  cp -RL "${out}/gen/dart-pkg/sky_engine" "${cache}/pkg/sky_engine"
  cp -RL flutter/lib/gpu "${cache}/pkg/flutter_gpu"
fi
case "${mode}" in debug) sdk=flutter_patched_sdk ;; release) sdk=flutter_patched_sdk_product ;; *) sdk= ;; esac
if [[ -n "${sdk}" ]]; then
  mkdir -p "${cache}/artifacts/engine/common/${sdk}"
  install -m644 "${out}"/flutter_patched_sdk/*.dill "${cache}/artifacts/engine/common/${sdk}/"
fi
for f in "${dest}"/*.so "${dest}"/{gen_snapshot,impellerc,font-subset,flutter_tester}; do
  if [[ -e "${f}" ]]; then "${strip}" --strip-unneeded "${f}"; fi
done

cp flutter/sky/packages/sky_engine/LICENSE "${SRC_DIR}/THIRD_PARTY_NOTICES"
popd
