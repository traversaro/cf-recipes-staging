#!/usr/bin/env bash
set -euxo pipefail

cp fixtures/*.wav tests/rtc/fixtures/

if [[ "${target_platform}" == linux-* ]]; then
  # The activation script of Rust selects GCC
  target="${CARGO_BUILD_TARGET//-/_}"
  export "CC_${target}=${CLANG}" "CXX_${target}=${CXX}" "CARGO_TARGET_${target^^}_LINKER=${CLANG}"
  export CC="${CLANG}"
fi

export LK_CUSTOM_WEBRTC="${SRC_DIR}/libwebrtc"
bash "${RECIPE_DIR}/build_webrtc.sh" "${SRC_DIR}/webrtc" "${LK_CUSTOM_WEBRTC}"

# bindgen, for yuv-sys
export LIBCLANG_PATH="${BUILD_PREFIX}/lib"
export BINDGEN_EXTRA_CLANG_ARGS="--sysroot=${CONDA_BUILD_SYSROOT}"

pushd livekit-rtc/rust-sdks
# the bundled copy, see patches/0002
find soxr-sys/src -name '*.[ch]' -delete
export CARGO_PROFILE_RELEASE_STRIP=none CARGO_PROFILE_RELEASE_DEBUG=line-tables-only  # temporary
cargo auditable build --locked --release --package livekit-ffi
cargo-bundle-licenses --format yaml --output THIRDPARTY.yml
cp "target/${CARGO_BUILD_TARGET}/release/liblivekit_ffi${SHLIB_EXT}" ../livekit/rtc/resources/
popd

"${PYTHON}" -m pip install ./livekit-rtc -vv --no-deps --no-build-isolation
