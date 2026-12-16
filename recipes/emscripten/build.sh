#!/usr/bin/env bash
set -euxo pipefail

export HOME="${SRC_DIR}/build-home"
mkdir -p "${HOME}"
dest="${PREFIX}/lib/emscripten-${PKG_VERSION}"

# emcc, em++, ... launchers are in git for 3.x and generated for newer versions
if [[ ! -e emcc ]]; then
  python tools/maint/create_entry_points.py
fi
# records the git revision
git config --global --add safe.directory "${SRC_DIR}"
python tools/install.py "${dest}"

pushd "${dest}"
# Runtime dependencies only, at the versions of package-lock.json
npm ci --omit=dev --no-audit --no-fund || npm install --omit=dev --no-audit --no-fund
rm -rf test tests
popd

cat > "${dest}/.emscripten" <<CFG
import os
LLVM_ROOT = os.path.expanduser(os.getenv('LLVM', '${PREFIX}/bin'))
BINARYEN_ROOT = os.path.expanduser(os.getenv('BINARYEN', '${PREFIX}'))
NODE_JS = os.path.expanduser(os.getenv('NODE_JS', '${PREFIX}/bin/node'))
CFG

mkdir -p "${PREFIX}/bin"
for f in "${dest}"/*.py; do
  n=$(basename "${f}" .py)
  if [[ -e "${dest}/${n}" ]]; then
    chmod +x "${dest}/${n}"
    # not a symlink: the launcher looks for ${0}.py
    printf '#!/bin/sh\nexec "%s" "$@"\n' "${dest}/${n}" > "${PREFIX}/bin/${n}"
    chmod +x "${PREFIX}/bin/${n}"
  fi
done
test -x "${PREFIX}/bin/emcc"
