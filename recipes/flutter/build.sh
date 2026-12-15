#!/usr/bin/env bash
set -euxo pipefail

export HOME="${SRC_DIR}/build-home"
dest="${PREFIX}/share/flutter"
cache="${dest}/bin/cache"
mkdir -p "${HOME}" "${cache}/artifacts"
export FLUTTER_SUPPRESS_ANALYTICS=true CI=true

[[ "$(sed -n 's/.*"frameworkVersion": *"\(.*\)",/\1/p' "${RECIPE_DIR}/flutter.version.json")" == "${PKG_VERSION}" ]]

cp -R packages LICENSE PATENT_GRANT analysis_options.yaml pubspec.yaml pubspec.lock "${dest}/"
mkdir -p "${dest}/bin/internal" "${dest}/dev" "${dest}/examples"
cp bin/internal/*.version "${dest}/bin/internal/"
touch "${dest}/dev/.keep" "${dest}/examples/.keep"
printf '%s' "${PKG_VERSION}" > "${dest}/version"
cp "${RECIPE_DIR}/flutter.version.json" "${cache}/"
sed -n 's/.*"engineRevision": *"\(.*\)",/\1/p' "${RECIPE_DIR}/flutter.version.json" > "${cache}/engine.stamp"
: > "${cache}/engine.realm"

# The Dart SDK of the environment, in the place where everything looks for it
mkdir -p "${cache}/dart-sdk"
for d in bin lib include; do ln -s "../../../../../${d}" "${cache}/dart-sdk/${d}"; done
printf '%s\n' "${dart_version}" > "${cache}/dart-sdk/version"

mkdir -p "${cache}/artifacts/material_fonts"
cp material_fonts/* "${cache}/artifacts/material_fonts/"

# --- the flutter command ------------------------------------------------------
tools="${dest}/packages/flutter_tools"
rm -rf "${tools}/test"
export PUB_CACHE="${dest}/pub-cache"
# lock file of the official SDK archive; it is not in git
cp "${RECIPE_DIR}/pubspec.lock" "${tools}/pubspec.lock"
(cd "${tools}" && dart pub get --enforce-lockfile)
# `kernel` snapshot: the same file works on every architecture (noarch)
dart --verbosity=error --snapshot="${cache}/flutter_tools.snapshot" --snapshot-kind=kernel \
  --packages="${tools}/.dart_tool/package_config.json" --no-enable-mirrors \
  "${tools}/bin/flutter_tools.dart"

# Licences of the Dart packages compiled in the snapshot
mkdir -p "${SRC_DIR}/pub_licenses"
for d in "${PUB_CACHE}"/hosted/pub.dev/*/; do
  n=$(basename "${d}")
  if [[ -f "${d}/LICENSE" ]]; then cp "${d}/LICENSE" "${SRC_DIR}/pub_licenses/${n}.txt"; fi
done
# Keep only what the tool reads at run time: the images of `flutter create`.
# The package configuration has to be relative to be relocatable.
"${BUILD_PREFIX}/bin/dart" "${RECIPE_DIR}/relocate_packages.dart" "${tools}/.dart_tool/package_config.json" "${PUB_CACHE}"
rm -rf "${tools}/.dart_tool/package_graph.json" "${tools}/.dart_tool/pub"

mkdir -p "${PREFIX}/bin"
install -m755 "${RECIPE_DIR}/flutter.sh" "${dest}/bin/flutter"
ln -s ../cache/dart-sdk/bin/dart "${dest}/bin/internal/dart"
printf '#!/bin/sh\nexec "$(dirname "$(readlink -f "$0")")/cache/dart-sdk/bin/dart" "$@"\n' > "${dest}/bin/dart"
chmod +x "${dest}/bin/dart"
ln -s ../share/flutter/bin/flutter "${PREFIX}/bin/flutter"
