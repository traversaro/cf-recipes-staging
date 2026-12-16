#!/usr/bin/env bash
# Upstream's tests: the framework with the packaged engine, and the flutter command.
set -euo pipefail
here="${PWD}"
export CI=true
# upstream's switch to skip the comparison with the reference images, that are
# downloaded. Run without it by hand: see "Checks" in docs/flutter.md
export SWARMING_TASK_ID=conda
# shellcheck source=/dev/null
. "${here}/tests/upstream_workspace.sh"
failed=()

# The tests of flutter_tools are not in the package
cp -R "${here}/packages/." "${sdk}/packages/"
# used by a test of the framework
cp -R "${here}/examples" "${sdk}/"
# for a browser, as all of flutter_web_plugins
rm -r "${sdk}/packages/flutter_driver/test/src/web_tests"
for p in flutter flutter_test flutter_localizations flutter_driver; do
  echo "=== ${p}"
  (cd "${sdk}/packages/${p}" && "${flutter}" test --no-pub --reporter=failures-only) \
    || failed+=("${p}")
done

echo "=== flutter_tools"
export FLUTTER_ROOT="${sdk}" TMPDIR="${here}/tmp"
mkdir -p "${TMPDIR}"
cd "${sdk}/packages/flutter_tools"
"${dart}" pub get > /dev/null
"${dart}" --enable-asserts test --reporter=failures-only test/general.shard || failed+=(flutter_tools)
rm -rf "${TMPDIR}"

echo "upstream tests: ${#failed[@]} packages failed ${failed[*]:-}"
[[ ${#failed[@]} == 0 ]]
