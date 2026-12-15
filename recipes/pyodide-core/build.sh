#!/usr/bin/env bash
set -euxo pipefail

export HOME="${SRC_DIR}/build-home"
export EM_CACHE="${SRC_DIR}/emcache"
export PYODIDE_JOBS="${CPU_COUNT}"
mkdir -p "${HOME}" "${EM_CACHE}/ports"
# settings for native code
unset CFLAGS CXXFLAGS CPPFLAGS LDFLAGS CC CXX AR AS LD NM RANLIB STRIP CMAKE_ARGS || true

# --- Emscripten with Pyodide's patches, in the layout of the emsdk -----------
em="${SRC_DIR}/emsdk/emsdk/upstream/emscripten"
mkdir -p "$(dirname "${em}")"
cp -RL "${PREFIX}/lib/emscripten-${emscripten_version}" "${em}"
for p in emsdk/patches/*.patch; do patch -d "${em}" -p1 --no-backup-if-mismatch < "${p}"; done
diff -w "${em}/src/struct_info_generated.json" src/js/struct_info_generated.json
ln -s "${PREFIX}/bin" "${SRC_DIR}/emsdk/emsdk/upstream/bin"
cp "${em}/.emscripten" "${SRC_DIR}/emsdk/emsdk/.emscripten"
cat > emsdk/emsdk/emsdk_env.sh <<EOF
export EMSDK="${SRC_DIR}/emsdk/emsdk"
export EM_CONFIG="${SRC_DIR}/emsdk/emsdk/.emscripten"
case ":\${PATH}:" in *":${em}:"*) ;; *) export PATH="${em}:\${PATH}" ;; esac
EOF
touch emsdk/emsdk/.complete
# pyodide_env.sh turns ccache on
sed -i 's/^export _EMCC_CCACHE=1/unset _EMCC_CCACHE/' pyodide_env.sh

# Ports: the sources of the recipe, with the marker of an unpacked download
cp -R ports/. "${EM_CACHE}/ports/"
python - "${em}" "${EM_CACHE}/ports" <<'EOF'
import pathlib, re, sys
em, ports = map(pathlib.Path, sys.argv[1:])
for name in ("zlib", "bzip2"):
    text = (em / f"tools/ports/{name}.py").read_text()
    version = re.search(r"^VERSION = '(.*)'", text, re.M)[1]
    url = re.search(r"fetch_project\('\w+', f'(.*?)'", text)[1].replace("{VERSION}", version)
    assert (ports / name / f"{name}-{version}").is_dir()
    (ports / name / ".emscripten_url").write_text(url + "\n")
EOF

# esbuild of conda-forge instead of the binary of the npm package
export ESBUILD_BINARY_PATH="${BUILD_PREFIX}/bin/esbuild"
sed -i "s/cd src\/js && npm ci$/cd src\/js \&\& npm ci --ignore-scripts \&\& npm install --no-save --ignore-scripts esbuild@${esbuild_version}/" Makefile
grep -F "esbuild@${esbuild_version}" Makefile
export CI=true

# --- build ----------------------------------------------------------------------
# no python.exe: a launcher for Windows, written in Go
make all-but-packages dist/pyodide.d.ts

# --- package ----------------------------------------------------------------------
dest="${PREFIX}/share/pyodide"
mkdir -p "${dest}" licenses
for f in pyodide.asm.mjs pyodide.asm.wasm pyodide.js pyodide.mjs pyodide.d.ts ffi.d.ts \
         package.json python python_cli_entry.mjs; do
  cp "dist/${f}" "${dest}/"
done
for p in micropip packaging; do
  SETUPTOOLS_SCM_PRETEND_VERSION_FOR_MICROPIP=0.11.1 python -m pip wheel --no-deps \
    --no-build-isolation --no-index -w wheelhouse "./wheels/${p}"
done
cp wheelhouse/*.whl "${dest}/"
python "${RECIPE_DIR}/finish.py" dist/python_stdlib.zip lock/pyodide-lock.json "${dest}"

py="cpython/build/Python-${python_version}"
cp "${py}/LICENSE" licenses/CPython.txt
cp cpython/downloads/libffi/LICENSE licenses/libffi.txt
cp cpython/downloads/zstd/LICENSE licenses/zstd.txt
cp cpython/downloads/lzma/COPYING licenses/xz.txt
cp ports/zlib/zlib-*/LICENSE licenses/zlib.txt
cp ports/bzip2/bzip2-*/LICENSE licenses/bzip2.txt
cp cpython/downloads/hiwire/LICENSE licenses/hiwire.txt
cp "${em}/LICENSE" licenses/emscripten.txt
cp "${em}/system/lib/libc/musl/COPYRIGHT" licenses/musl.txt
# for the packages that bundle a copy
mkdir -p "${PREFIX}/share/doc/pyodide-core"
cp LICENSE licenses/Pyodide.txt
cp -R licenses "${PREFIX}/share/doc/pyodide-core/"
