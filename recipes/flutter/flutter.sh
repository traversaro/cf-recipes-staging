#!/bin/sh
# Launcher of the conda package. Unlike upstream's, it needs no git checkout and
# never updates anything: the SDK may be read-only.
bin=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
FLUTTER_ROOT=$(dirname "$bin")
export FLUTTER_ROOT
export FLUTTER_ALREADY_LOCKED=true
export FLUTTER_CONDA_PACKAGE=true
tools="$FLUTTER_ROOT/packages/flutter_tools"
# shellcheck disable=SC2086
exec "$bin/cache/dart-sdk/bin/dart" --packages="$tools/.dart_tool/package_config.json" \
  $FLUTTER_TOOL_ARGS "$bin/cache/flutter_tools.snapshot" "$@"
