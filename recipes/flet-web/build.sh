#!/usr/bin/env bash
set -euxo pipefail

# Do not touch the real home: flutter writes ~/.config/flutter, ~/.dart-tool, ...
export HOME="${SRC_DIR}/build-home"
export PUB_CACHE="${SRC_DIR}/pub-cache"
mkdir -p "${HOME}" "${PUB_CACHE}"
export CI=true
export FLUTTER_SUPPRESS_ANALYTICS=true DART_SUPPRESS_ANALYTICS=true
flutter_cache="${BUILD_PREFIX}/share/flutter/bin/cache"
pyodide="${BUILD_PREFIX}/share/pyodide"

# Upstream pins one exact Flutter version per release
wanted=$(sed -n 's/.*"flutter": *"\([^"]*\)".*/\1/p' flet-src/.fvmrc)
have=$(sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' "${flutter_cache}/flutter.version.json")
if [[ "${wanted}" != "${have}" ]]; then
  echo "flet ${PKG_VERSION} needs Flutter ${wanted}, the recipe provides ${have}"
  exit 1
fi

pushd flet-src/client
# The only network access of the build: pub.dev packages, checked against the
# sha256 hashes of pubspec.lock (git dependencies are locked by commit)
flutter pub get --enforce-lockfile
# Same command as upstream's CI
flutter build web --wasm --no-pub
popd

web=flet-src/client/build/web
# Same post-processing as upstream's CI (build_web job of .github/workflows/ci.yml)
"${PYTHON}" - "${web}" <<'PY'
import sys
from pathlib import Path
sys.path.insert(0, "flet-src/sdk/python/packages/flet-cli/src/flet_cli/utils")
from web_fonts import defer_web_fonts
deferred, removed = defer_web_fonts(Path(sys.argv[1]))
assert deferred and removed, "unexpected FontManifest.json"
PY
cp "${flutter_cache}/flutter_web_sdk/flutter_js/flutter.js.map" "${web}/"
# left over by the flutter tool
rm -f "${web}/.last_build_id"

cp "${web}/assets/NOTICES" THIRD_PARTY_NOTICES
cp -R "${web}" src/flet_web/web

# Pyodide for `flet publish` without CDN, like in the PyPI wheel (but no
# python.exe/python.bat: launchers to run Pyodide in Node.js on Windows)
cp -RL "${pyodide}" src/flet_web/web/pyodide
cp -R "${BUILD_PREFIX}/share/doc/pyodide-core/licenses" pyodide_licenses

"${PYTHON}" -m pip install . -vv --no-deps --no-build-isolation
