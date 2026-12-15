#!/usr/bin/env bash
set -euxo pipefail

export HOME="${SRC_DIR}/build-home"
export PUB_CACHE="${SRC_DIR}/pub-cache"
mkdir -p "${HOME}" "${PUB_CACHE}"
export CI=true
export FLUTTER_SUPPRESS_ANALYTICS=true DART_SUPPRESS_ANALYTICS=true
export PATH="${SRC_DIR}/flutter/bin:${PATH}"
git config --global --add safe.directory "${SRC_DIR}/flutter"

wanted=$(sed -n 's/.*"flutter": *"\([^"]*\)".*/\1/p' flet-src/.fvmrc)
have=$(sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' flutter/bin/cache/flutter.version.json)
[[ "${wanted}" == "${have}" ]]

# cmake is called by flutter, so it can only be configured from the environment
export CMAKE_PREFIX_PATH="${PREFIX}"
export JAVA_HOME="${PREFIX}/lib/jvm"

pushd flet-src/client
# "light" flavor, as in upstream's CI
sed -i '/--FAT_CLIENT_START--/,/--FAT_CLIENT_END--/d' pubspec.yaml lib/main.dart
# not --enforce-lockfile: dropping the packages above also drops them from
# pubspec.lock. The versions of the remaining ones must not change.
cp pubspec.lock pubspec.lock.orig
flutter pub get
if diff pubspec.lock.orig pubspec.lock | grep '^>'; then
  echo "pub changed the locked dependencies"
  exit 1
fi
flutter build linux --release --no-pub -v --build-name="${PKG_VERSION}" --build-number="${PKG_BUILDNUM}"
bundle=build/linux/x64/release/bundle
popd

dest="${PREFIX}/lib/flet-desktop-client"
mkdir -p "${dest}"
cp -R "flet-src/client/${bundle}"/. "${dest}/"
# needs libjvm.so and is only used on Android
rm -f "${dest}/lib/libdartjni.so"

gunzip -c "${dest}/data/flutter_assets/NOTICES.Z" > THIRD_PARTY_NOTICES
