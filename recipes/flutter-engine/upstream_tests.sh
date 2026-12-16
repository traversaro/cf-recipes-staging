#!/usr/bin/env bash
# upstream_tests.sh OUT_DIR: the engine's own tests, with upstream's runner (in engine/src)
#   * C++ unit tests, except those that need a GPU API (Impeller, GL, Vulkan)
#   * the tests of dart:ui in testing/dart, with flutter_tester
# All of them run, the failures are listed at the end.
set -uo pipefail
out=$1
here=$(dirname "${BASH_SOURCE[0]}")
variant=$(basename "${out}")
logs="${SRC_DIR}/test-logs"
export PYTHONDONTWRITEBYTECODE=1
failed=()

# For the GTK tests: a display (the keyboard files are not where Xvfb looks for them;
# without -noreset it refuses connections for a moment each time that the last client
# exits) and a D-Bus session, where GTK starts the accessibility bus of at-spi2-core
Xvfb -displayfd 3 -noreset -screen 0 1280x1024x24 \
  -xkbdir "${BUILD_PREFIX}/share/xkeyboard-config-2" \
  3> "${SRC_DIR}/display" > "${SRC_DIR}/xvfb.log" 2>&1 &
xvfb=$!
trap 'kill "${xvfb}" 2> /dev/null' EXIT
for _ in $(seq 30); do [[ -s "${SRC_DIR}/display" ]] && break; sleep 1; done
if [[ ! -s "${SRC_DIR}/display" ]]; then cat "${SRC_DIR}/xvfb.log"; failed+=(Xvfb); fi
DISPLAY=":$(< "${SRC_DIR}/display")"
export DISPLAY
session=("${PREFIX}/bin/dbus-run-session" --dbus-daemon="${PREFIX}/bin/dbus-daemon"
  --config-file="${PREFIX}/share/dbus-1/session.conf" --)

# GNOME's settings: upstream's copy for the tests, some machines have none
export GSETTINGS_BACKEND=memory
export GSETTINGS_SCHEMA_DIR="${PWD}/${out}/gen/flutter/shell/platform/linux/assets/ubuntu-20.04"

excluded=$(sed -n "/^#/d; s/^\[$(uname -m)\] //; /^\[/d; p" "${here}/upstream_tests_excluded.txt" | paste -sd:)
while read -r name; do
  mkdir -p "${logs}/${name}"
  # used by the programs when upstream's runner asks for the list of their tests
  if GTEST_FILTER="-${excluded}" "${session[@]}" python flutter/testing/run_tests.py --variant "${variant}" \
      --no-skia-gold --quiet --logs-dir "${logs}/${name}" --type engine --engine-filter "${name}"; then
    echo "passed: ${name}"
  else
    failed+=("${name}")
  fi
done < <(grep -v '^#' "${here}/upstream_tests.txt")

mkdir -p "${logs}/dart"
if python flutter/testing/run_tests.py --variant "${variant}" --no-skia-gold \
    --logs-dir "${logs}/dart" --type dart > "${logs}/dart.txt" 2>&1; then
  echo "passed: dart ($(grep -c 'All tests passed' "${logs}/dart.txt") runs)"
else
  grep -E -A25 '\[E\]|Unhandled exception' "${logs}/dart.txt" | head -300
  grep -A1000 'The following commands failed' "${logs}/dart.txt" | grep -o '[a-z0-9_]*\.dart\.dill' | sort -u
  failed+=(dart)
fi

echo "upstream tests: ${#failed[@]} suites failed ${failed[*]:-}"
[[ ${#failed[@]} == 0 ]]
