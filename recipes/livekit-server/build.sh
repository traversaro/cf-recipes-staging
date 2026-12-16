#!/bin/bash
set -euxo pipefail

go-licenses save ./cmd/server --save_path library_licenses

go build -v -trimpath -ldflags "-s -w" -o "${PREFIX}/bin/livekit-server" ./cmd/server

if [[ "${build_platform}" == "${target_platform}" ]]; then
  # like upstream's `mage test`, the default on macOS is too low
  ulimit -Sn 10000
  # The multi-node tests use a Redis server on the default port
  redis-server --save "" --port 6379 &
  redis_pid=$!
  trap 'kill ${redis_pid}' EXIT
  # Skipped: two tests that depend on timing, and fail now and then also with the
  # unmodified sources outside of conda-build
  flaky='TestFirstAnswerMissedDuringICERestart|TestForwardSampleBuffer_Concurrent'
  # not ./..., that also matches the Go module cache of the recipe
  go test -count=1 -timeout=20m -skip "${flaky}" $(go list ./pkg/... ./test/... | grep -v /pkg/service)
  # these also have tests that start containers, there is no Docker here
  go test -count=1 -timeout=20m ./pkg/service/... -docker=false
fi
