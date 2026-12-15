#!/usr/bin/env bash
# Upstream's test suite with the Node.js runtime. Not run:
#   test_core_python      CPython's own tests: they are in a package ("test") that is not built
#   test_static_typing    checks the sources with mypy
#   test_cmdline_runner   needs pyodide-build and a cross-compilation environment
# The tests that need compiled packages (numpy, ...) are skipped by the suite itself.
set -euxo pipefail
export HOME="${PWD}/home"
mkdir -p "${HOME}"
python -m pip install --no-deps --no-build-isolation ./pytest-pyodide

# upstream tests a directory with some more files than the release
cp -R "${PREFIX}/share/pyodide" dist
cp src/templates/{makesnap.mjs,test.html,module_test.html,console.html,console-v2.html} dist/
(cd dist && node --experimental-wasm-stack-switching makesnap.mjs)

python -m pytest src/tests --rt node --dist-dir "${PWD}/dist" -q -rfE --tb=short \
  --ignore=src/tests/test_core_python.py \
  --ignore=src/tests/test_static_typing.py \
  --ignore=src/tests/test_cmdline_runner.py
