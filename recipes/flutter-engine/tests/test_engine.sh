#!/usr/bin/env bash
# Every library resolves, and the host tools work.
set -euxo pipefail
mode=$1
case "$(uname -m)" in x86_64) cpu=x64 ;; aarch64) cpu=arm64 ;; esac
cache="${PREFIX}/share/flutter/bin/cache"
dir="${cache}/artifacts/engine/linux-${cpu}"
[[ "${mode}" == debug ]] || dir="${dir}-${mode}"

for f in libflutter_linux_gtk.so gen_snapshot flutter_linux/flutter_linux.h; do test -s "${dir}/${f}"; done
for f in "${dir}"/*.so "${dir}/gen_snapshot"; do
  ldd "${f}" > ldd.txt
  if grep "not found" ldd.txt; then exit 1; fi
done
"${dir}/gen_snapshot" --version 2>&1 | grep -F "3.13.7"

if [[ "${mode}" == debug ]]; then
  # shader compiler
  cat > s.frag <<'GLSL'
#include <flutter/runtime_effect.glsl>
uniform vec2 size;
out vec4 color;
void main() { color = vec4(FlutterFragCoord().xy / size, 0.0, 1.0); }
GLSL
  "${dir}/impellerc" --sksl --runtime-stage-gles --iplr --input=s.frag \
    --sl=s.iplr --spirv=s.spirv --input-type=frag \
    --include="${dir}/shader_lib"
  test -s s.iplr
  # Dart program on the JIT engine
  printf 'import "dart:ui"; void main() { print("ui ${const Size(2, 3).width * 2}"); }\n' > t.dart
  "${PREFIX}/bin/dartaotruntime" "${dir}/frontend_server_aot.dart.snapshot" \
    --sdk-root "${cache}/artifacts/engine/common/flutter_patched_sdk/" --target=flutter \
    --output-dill t.dill t.dart
  # the tester waits for more commands after the program
  timeout 30 "${dir}/flutter_tester" --non-interactive --run-forever=false \
    --disable-vm-service --enable-software-rendering \
    --icu-data-file-path="${dir}/icudtl.dat" t.dill 2>&1 | tee out.txt || true
  grep -F "ui 4.0" out.txt
fi
