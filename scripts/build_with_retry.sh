#!/usr/bin/env bash
# rattler-build, again if a git server fails (frequent with the ~20 sources of the
# Flutter engine). Compilation errors are not retried.
set -uo pipefail
for attempt in 1 2 3 4; do
  rattler-build build "$@" 2>&1 | tee build.log
  status=${PIPESTATUS[0]}
  if [[ ${status} == 0 ]]; then exit 0; fi
  if ! grep -q "Error fetching Git repository" build.log; then exit "${status}"; fi
  echo "attempt ${attempt}: source download failed, retrying"
  sleep $((attempt * 30))
done
exit "${status}"
