#!/usr/bin/env bash
set -euxo pipefail

export HOME="${SRC_DIR}/build-home"
export EM_CACHE="${SRC_DIR}/emcache"
mkdir -p "${HOME}" "${EM_CACHE}"

pushd engine/src
for p in "${RECIPE_DIR}"/patches/*.patch; do
  patch -p1 --no-backup-if-mismatch < "${p}"
done
python "${RECIPE_DIR}/package_config.py" flutter/third_party/dart

# --- tools where the GN files expect them -----------------------------------
link() { rm -rf "$2"; mkdir -p "$(dirname "$2")"; ln -sfn "$1" "$2"; }
link "${BUILD_PREFIX}" flutter/buildtools/linux-x64/clang
link "${BUILD_PREFIX}/bin/gn" flutter/third_party/gn/gn
link "${BUILD_PREFIX}/bin" flutter/prebuilts/linux-x64/esbuild/bin
dart="${SRC_DIR}/dart-sdk"
mkdir -p "${dart}"
for d in bin lib include; do ln -sfn "${BUILD_PREFIX}/${d}" "${dart}/${d}"; done
printf '%s\n' "${dart_version}" > "${dart}/version"
link "${dart}" flutter/prebuilts/linux-x64/dart-sdk
link "${dart}" flutter/third_party/dart/tools/sdks/dart-sdk
# layout of the emsdk
em="${PREFIX}/lib/emscripten-${emscripten_version}"
link "${em}" flutter/prebuilts/emsdk/upstream/emscripten
cp "${em}/.emscripten" flutter/prebuilts/emsdk/.emscripten

# --- build --------------------------------------------------------------------
python flutter/tools/gn --web --runtime-mode=release --no-rbe --no-goma \
  --no-dart-version-git-info --gn-args="use_default_linux_sysroot=false is_minimal_linux=true"
# fill the Emscripten cache once, not from parallel compilations
echo 'int main(){return 0;}' > "${SRC_DIR}/t.cc"
"${em}/em++" "${SRC_DIR}/t.cc" -o "${SRC_DIR}/t.js"
ninja -k 50 -C out/wasm_release -j"${CPU_COUNT}" flutter/web_sdk:flutter_web_sdk_archive

# --- install --------------------------------------------------------------------
mkdir -p "${PREFIX}/share/flutter/bin/cache/flutter_web_sdk"
cp -RL out/wasm_release/flutter_web_sdk/. "${PREFIX}/share/flutter/bin/cache/flutter_web_sdk/"
cp flutter/sky/packages/sky_engine/LICENSE "${SRC_DIR}/THIRD_PARTY_NOTICES"
popd
