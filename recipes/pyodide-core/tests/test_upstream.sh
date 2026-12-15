#!/usr/bin/env bash
# Upstream's test suite with the Node.js runtime. Not run:
#   test_core_python      CPython's own tests: they are in a package ("test") that is not built
#   test_static_typing    checks the sources with mypy
#   test_pytest_wrapper   tests a tool of the source tree
#   test_cmdline_runner   needs pyodide-build and a cross-compilation environment
# See also known_failures.txt. The tests that need compiled packages (numpy, ...) are skipped by the suite itself.
set -euxo pipefail
export HOME="${PWD}/home"
mkdir -p "${HOME}"
python -m pip install --no-deps --no-build-isolation ./pytest-pyodide

# upstream tests a directory with some more files than the release
cp -R "${PREFIX}/share/pyodide" dist
cp src/templates/{makesnap.mjs,test.html,module_test.html,console.html,console-v2.html} dist/
(cd dist && node --experimental-wasm-stack-switching makesnap.mjs)

deselect=()
while read -r t; do deselect+=(--deselect "${t}"); done < <(grep -v '^#' tests/known_failures.txt)
# One process per file: a Node.js session broken by a test is reused by the next file
failed=()
for f in src/tests/test_*.py; do
  case "${f##*/}" in
    test_core_python.py | test_static_typing.py | test_cmdline_runner.py | test_pytest_wrapper.py) continue ;;
  esac
  status=0
  python -m pytest "${f}" --rt node --dist-dir "${PWD}/dist" -q -rfE --tb=short --timeout=300 \
    "${deselect[@]}" || status=$?
  # 5: no test for this runtime in the file
  [[ ${status} == 0 || ${status} == 5 ]] || failed+=("${f}")
done
echo "upstream tests: ${#failed[@]} files failed ${failed[*]:-}"
[[ ${#failed[@]} == 0 ]]
