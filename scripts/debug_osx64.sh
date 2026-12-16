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
python = "3.13.*"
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
for k in 1 2 3; do
  echo "##### metadata test $k"
  run python tests/with_livekit_server.py pytest -v -s --timeout=120 -o log_cli=true -o log_cli_level=DEBUG \
    tests/rtc/test_e2e.py -k "video_frame_metadata or reconnect" 2>&1 | cut -c1-600 | tail -250
done
echo "##### all"
for k in 1 2; do
  run python tests/with_livekit_server.py pytest -v -s --timeout=200 tests/rtc livekit-rtc/tests 2>&1 | cut -c1-300 | tail -120
done
echo "##### lldb"
cat > run.lldb <<'EOF'
process handle SIGPIPE -n false -p true -s false
run
thread backtrace
thread backtrace all
quit 1
EOF
run python tests/with_livekit_server.py lldb --batch -s run.lldb -- "$P/bin/python" -m pytest -v -s --timeout=200 \
  tests/rtc/test_e2e.py livekit-rtc/tests/test_e2ee_per_participant.py 2>&1 | cut -c1-400 | tail -600
ls -la ~/Library/Logs/DiagnosticReports/ || true
