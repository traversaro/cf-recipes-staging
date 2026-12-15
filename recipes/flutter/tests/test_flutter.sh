#!/usr/bin/env bash
# Create an app, run its tests, and check that nothing is written in $PREFIX.
set -euxo pipefail
export HOME="${PWD}/home" PUB_CACHE="${PWD}/pub-cache"
mkdir -p "${HOME}"
chmod -R a-w "${PREFIX}/share/flutter" || true
trap 'chmod -R u+w "${PREFIX}/share/flutter" || true' EXIT
find "${PREFIX}/share/flutter" | sort > before.txt

flutter --version | tee version.txt
grep -F "Flutter ${PKG_VERSION}" version.txt
flutter config --no-analytics --enable-linux-desktop > /dev/null
flutter create --platforms=linux,web --project-name demo demo
cd demo
flutter analyze
flutter test
cd ..
# other targets fail with a clear message instead of downloading binaries
if (cd demo && flutter precache --android > ../android.txt 2>&1); then cat android.txt; exit 1; fi
grep -F "does not support" android.txt

find "${PREFIX}/share/flutter" | sort > after.txt
diff before.txt after.txt
