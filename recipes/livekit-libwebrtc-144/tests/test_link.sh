#!/usr/bin/env bash
set -euxo pipefail

webrtc="${CONDA_PREFIX}/lib/livekit-libwebrtc"
# as webrtc-sys: the definitions of the first line of these files
defines=$(head -q -n1 "${webrtc}/webrtc.ninja" "${webrtc}/desktop_capture.ninja" | grep -oE -- '-D[^ ]+' | sort -u)
${CXX} ${CXXFLAGS:-} -std=c++20 ${defines} -I"${webrtc}/include" -I"${webrtc}/include/third_party/abseil-cpp" \
  tests/test_link.cpp -o test_link -L"${webrtc}/lib" -L"${CONDA_PREFIX}/lib" \
  -Wl,-rpath,"${CONDA_PREFIX}/lib" -llivekit-webrtc
./test_link

# the runtime library has the milestone in its name, and does not export BoringSSL
if [[ "$(uname)" == Linux ]]; then
  ${READELF} -d test_link | grep "liblivekit-webrtc.so.$1"
  ! ${NM} -D --defined-only "${webrtc}/lib/liblivekit-webrtc.so" | grep -E ' (SSL|EVP|CRYPTO|X509)_'
fi
