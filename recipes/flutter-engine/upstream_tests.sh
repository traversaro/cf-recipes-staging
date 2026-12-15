#!/usr/bin/env bash
# upstream_tests.sh OUT_DIR: the engine's own tests, with upstream's runner (in engine/src)
#   * C++ unit tests, except those that need a GPU API (Impeller, GL, Vulkan)
#   * the tests of dart:ui in testing/dart, with flutter_tester
# All of them run, the failures are listed at the end.
set -uo pipefail
out=$1
here=$(dirname "${BASH_SOURCE[0]}")
variant=$(basename "${out}")
export PYTHONDONTWRITEBYTECODE=1
failed=()
while read -r name; do
  if ! python flutter/testing/run_tests.py --variant "${variant}" --no-skia-gold --quiet \
      --logs-dir "${SRC_DIR}/test-logs/${name}" --type engine --engine-filter "${name}"; then
    failed+=("${name}")
  fi
done < <(grep -v '^#' "${here}/upstream_tests.txt")
if ! python flutter/testing/run_tests.py --variant "${variant}" --no-skia-gold --quiet \
    --logs-dir "${SRC_DIR}/test-logs/dart" --type dart; then
  failed+=(dart)
fi
echo "upstream tests: ${#failed[@]} suites failed ${failed[*]:-}"
[[ ${#failed[@]} == 0 ]]
