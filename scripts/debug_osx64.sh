#!/usr/bin/env bash
# temporary
set -x
sudo DevToolsSecurity -enable || true
sysctl machdep.cpu.brand_string machdep.cpu.features machdep.cpu.leaf7_features hw.ncpu
pixi exec --spec rattler-index -- rattler-index fs "$OUT" || true
mkdir -p dbg && cd dbg
cat > pixi.toml <<EOF
[workspace]
name = "dbg"
channels = ["file://$OUT", "conda-forge"]
platforms = ["osx-64"]
[dependencies]
livekit = "1.3.*"
livekit-server = "*"
livekit-api = "*"
matplotlib-base = "*"
pytest = "*"
pytest-asyncio = "*"
pytest-timeout = "*"
python = "3.14.*"
EOF
pixi install
P=$PWD/.pixi/envs/default
if [[ -d "$P"/etc/conda/test-files/livekit/1 ]]; then
  cd "$P"/etc/conda/test-files/livekit/1
else  # the current package has no tests
  git clone --depth 1 -b rtc-v1.3.0 https://github.com/livekit/python-sdks src
  mkdir t && cp -r src/pyproject.toml src/tests t/ && mkdir t/livekit-rtc && cp -r src/livekit-rtc/tests t/livekit-rtc/
  cp ../recipes/livekit/tests/with_livekit_server.py t/tests/
  cd t
fi
pixi list --manifest-path "$P/../../../pixi.toml" livekit
run() { pixi run --manifest-path "$P/../../../pixi.toml" "$@"; }
set +x
export PYTHONFAULTHANDLER=1 LK_LOG=1
tests=(
  "tests/rtc/test_e2e.py::test_video_frame_metadata"
  "tests/rtc/test_e2e.py::test_full_reconnect_preserves_local_publication_object"
  "livekit-rtc/tests/test_e2ee_per_participant.py"
  "livekit-rtc/tests/test_e2ee_shared_key.py"
  "livekit-rtc/tests/test_change_video_quality.py"
)
mkdir -p /tmp/logs
for k in $(seq 1 12); do
  for t in "${tests[@]}"; do
    n=$(basename "$t" | tr ':' '_'); log=/tmp/logs/$n.$k
    run python tests/with_livekit_server.py pytest -v -s --timeout=120 "$t" > "$log" 2>&1
    echo "RESULT $n $k status=$? $(grep -oE '[0-9]+ (passed|failed).*s' "$log" | tail -1) $(grep -m1 'Check failed' "$log")"
  done
  uptime
done
for log in /tmp/logs/*; do
  if grep -qE " failed|Fatal|Check failed" "$log"; then
    echo "##### $log"; grep -vE "duplicate codecs|_pytest|pluggy|asyncio/" "$log" | cut -c1-330 | tail -90
  fi
done
