"""Print the `source:` entries of the engine components pinned by Flutter's DEPS.

Usage: python gen_sources.py FLUTTER_CHECKOUT linux|web

Run it for a new Flutter version and paste the output in recipe.yaml
(`linux`: recipes/flutter-engine, `web`: recipes/flutter-web-sdk).
"""

import sys

COMMON = """
flutter/third_party/boringssl/src
flutter/third_party/dart
flutter/third_party/dart/third_party/perfetto/src
flutter/third_party/dart/third_party/pkg/core
flutter/third_party/dart/third_party/pkg/test
flutter/third_party/dart/third_party/pkg/tools
flutter/third_party/gtest-parallel
flutter/third_party/libtess2
flutter/third_party/skia
flutter/third_party/vulkan-deps
flutter/third_party/wuffs
""".split()
# Everything is compiled to WASM with the bundled copies, there is no system library
# Only for the tests of the native engine
TESTS = """
flutter/third_party/dart/third_party/pkg/native
flutter/third_party/dart/third_party/pkg/protobuf
flutter/third_party/dart/third_party/pkg/vector_math
""".split()
WEB = """
flutter/third_party/inja
flutter/third_party/json
flutter/third_party/shaderc
flutter/third_party/vulkan_memory_allocator
third_party/abseil-cpp
flutter/third_party/brotli
flutter/third_party/flatbuffers
flutter/third_party/freetype2
flutter/third_party/harfbuzz
flutter/third_party/icu
flutter/third_party/libjpeg-turbo/src
flutter/third_party/libpng
flutter/third_party/libwebp
flutter/third_party/rapidjson
flutter/third_party/zlib
""".split()

root, kind = sys.argv[1:]

# rattler-build needs remotes with a HEAD branch, these mirrors have none
UPSTREAM = {
    "https://flutter.googlesource.com/third_party/json.git": "https://github.com/nlohmann/json.git",
}


def load(text):
    ns = {"Str": str}
    ns["Var"] = lambda k: {"host_os": "linux", "host_cpu": "x64", **ns["vars"]}.get(k, "")
    exec(text, ns)
    return ns


deps = load(open(f"{root}/DEPS").read())["deps"]
if kind == "web":
    unused = ("boringssl/src", "gtest-parallel", "perfetto/src")
    COMMON = [p for p in COMMON if not p.endswith(unused)] + WEB
else:
    COMMON += TESTS
# vulkan-deps has submodules (SPIRV-Cross, glslang, ...), that rattler-build fetches too
for path in sorted(COMMON, key=lambda p: (p.count("/"), p)):
    d = deps["engine/src/" + path]
    url, rev = (d if isinstance(d, str) else d["url"]).split("@")
    print(f"  - git: {UPSTREAM.get(url, url)}\n    rev: {rev}\n    depth: 1\n    target_directory: engine/src/{path}")
