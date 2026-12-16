#!/usr/bin/env bash
set -euxo pipefail

webrtc="${CONDA_PREFIX}/lib/livekit-libwebrtc"
# as webrtc-sys: the definitions of the first line of these files
defines=$(awk 'FNR == 1' "${webrtc}/webrtc.ninja" "${webrtc}/desktop_capture.ninja" | grep -oE -- '-D[^ ]+' | sort -u)
${CXX} ${CXXFLAGS} -std=c++20 ${defines} -I"${webrtc}/include" -I"${webrtc}/include/third_party/abseil-cpp" \
  tests/test_link.cpp -o test_link ${LDFLAGS} -L"${webrtc}/lib" -llivekit-webrtc
./test_link

# the runtime library has the milestone in its name, and does not export BoringSSL
if [[ "$(uname)" == Linux ]]; then
  ${READELF} -d test_link | grep "liblivekit-webrtc.so.$1"
  ! ${NM} -D --defined-only "${webrtc}/lib/liblivekit-webrtc.so" | grep -E ' (SSL|EVP|CRYPTO|X509)_'
else
  # webrtc-sys also uses these classes
  ${NM} -gU "${webrtc}/lib/liblivekit-webrtc.dylib" | grep -F 'OBJC_CLASS_$_RTCDefaultVideoEncoderFactory'
fi
