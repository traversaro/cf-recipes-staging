#!/usr/bin/env bash
set -euxo pipefail

cp lfs/welcome.wav data/

if [[ "${target_platform}" == linux-* ]]; then
  # The activation script of Rust selects GCC
  target="${CARGO_BUILD_TARGET//-/_}"
  export "CC_${target}=${CLANG}" "CXX_${target}=${CXX}" "CARGO_TARGET_${target^^}_LINKER=${RECIPE_DIR}/linker.sh"
  export CC="${CLANG}"
fi

export LK_CUSTOM_WEBRTC="${SRC_DIR}/libwebrtc"
bash "${RECIPE_DIR}/build_webrtc.sh" "${SRC_DIR}/webrtc" "${LK_CUSTOM_WEBRTC}"

# bindgen, for yuv-sys
export LIBCLANG_PATH="${BUILD_PREFIX}/lib"
export BINDGEN_EXTRA_CLANG_ARGS="--sysroot=${CONDA_BUILD_SYSROOT}"
# the bundled copy, see patches/rust-0002
find client-sdk-rust/soxr-sys/src -name '*.[ch]' -delete

# it runs on the build machine
env -u CARGO_BUILD_TARGET cargo install --locked --path uniffi-bindgen-cpp/bindgen --root "${SRC_DIR}/tools"
# The generator of the UniFFI bindings reads these symbols, they are removed at the end
[[ "${target_platform}" == linux-* ]] && export CARGO_PROFILE_RELEASE_STRIP=none

run_tests=OFF
[[ "${build_platform}" == "${target_platform}" ]] && run_tests=ON

cmake ${CMAKE_ARGS} -S . -B build -G Ninja \
  -DLIVEKIT_VERSION="${PKG_VERSION}" \
  -DLIVEKIT_USE_SYSTEM_PROTOBUF=ON \
  -DLIVEKIT_USE_SYSTEM_DEPS=ON \
  -DLIVEKIT_FFI_UNSTRIPPED=ON \
  -DLIVEKIT_UNIFFI_BINDGEN_CPP="${SRC_DIR}/tools/bin/uniffi-bindgen-cpp" \
  -DRUST_TARGET_TRIPLE="${CARGO_BUILD_TARGET}" \
  -DLIVEKIT_BUILD_TESTS="${run_tests}"
cmake --build build

if [[ "${run_tests}" == ON ]]; then
  build/bin/livekit_unit_tests
  # Not run:
  # * PlatformAudio needs sound devices, upstream's CI does not run these tests either
  # * DefineDuplicateSchemaFails expects that a schema cannot be replaced. The server allows
  #   it since 1.14.0 (livekit/livekit#5183), upstream tests this release with 1.13.3
  # * ServerDeletedRoom calls the LiveKit CLI (lk), that is not on conda-forge
  # * MultiPacket sends data frames of 196 kB, in 13 packets that are not sent again if they
  #   are lost. On some machines of the CI packets of every frame are lost. On the Intel
  #   machines of macOS, that are slow, this also happens in the tests of encrypted frames
  skip='PlatformAudioIntegrationTest.*:DataTrackE2ETest.DefineDuplicateSchemaFails'
  skip+=':RoomTest.ServerDeletedRoomDisconnectsAndTearsDownLocally:*.PublishesAndReceivesFramesEndToEnd/MultiPacket'
  [[ "${target_platform}" == osx-64 ]] && skip+=':*.PublishesAndReceivesEncryptedFramesEndToEnd*'
  python "${RECIPE_DIR}/tests/with_livekit_server.py" build/bin/livekit_integration_tests --gtest_filter="-${skip}"
fi

cmake --install build
[[ "${target_platform}" == linux-* ]] && "${STRIP}" "${PREFIX}/lib/liblivekit_cpp_ffi.so"
pushd client-sdk-rust
cargo-bundle-licenses --format yaml --output THIRDPARTY.yml
popd
