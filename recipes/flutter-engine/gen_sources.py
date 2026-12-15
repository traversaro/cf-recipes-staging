"""Print the `source:` entries of the engine components pinned by Flutter's DEPS.

Usage: python gen_sources.py FLUTTER_CHECKOUT linux|web

Run it for a new Flutter version and paste the output in recipe.yaml
(`linux`: recipes/flutter-engine, `web`: recipes/flutter-web-sdk).
"""

import subprocess
import sys

COMMON = """
flutter/third_party/boringssl/src
flutter/third_party/dart
flutter/third_party/dart/third_party/perfetto/src
flutter/third_party/dart/third_party/pkg/core
flutter/third_party/dart/third_party/pkg/test
flutter/third_party/dart/third_party/pkg/tools
flutter/third_party/googletest
flutter/third_party/gtest-parallel
flutter/third_party/inja
flutter/third_party/json
flutter/third_party/libtess2
flutter/third_party/shaderc
flutter/third_party/skia
flutter/third_party/vulkan-deps
flutter/third_party/vulkan_memory_allocator
flutter/third_party/wuffs
third_party/abseil-cpp
""".split()
# Everything is compiled to WASM with the bundled copies, there is no system library
WEB = """
flutter/third_party/angle
flutter/third_party/benchmark
flutter/third_party/brotli
flutter/third_party/expat
flutter/third_party/flatbuffers
flutter/third_party/freetype2
flutter/third_party/glfw
flutter/third_party/harfbuzz
flutter/third_party/icu
flutter/third_party/libjpeg-turbo/src
flutter/third_party/libpng
flutter/third_party/libwebp
flutter/third_party/rapidjson
flutter/third_party/re2
flutter/third_party/zlib
""".split()

root, kind = sys.argv[1:]

# rattler-build needs remotes with a HEAD branch, these mirrors have none
UPSTREAM = {
    "https://flutter.googlesource.com/third_party/json.git": "https://github.com/nlohmann/json.git",
    "https://flutter.googlesource.com/third_party/glfw": "https://github.com/glfw/glfw.git",
}


def load(text):
    ns = {"Str": str}
    ns["Var"] = lambda k: {"host_os": "linux", "host_cpu": "x64", **ns["vars"]}.get(k, "")
    exec(text, ns)
    return ns


deps = load(open(f"{root}/DEPS").read())["deps"]
for path in sorted(COMMON + (WEB if kind == "web" else []), key=lambda p: (p.count("/"), p)):
    d = deps["engine/src/" + path]
    url, rev = (d if isinstance(d, str) else d["url"]).split("@")
    print(f"  - git: {UPSTREAM.get(url, url)}\n    rev: {rev}\n    depth: 1\n    target_directory: engine/src/{path}")
    if path.endswith("vulkan-deps"):
        # vulkan-deps has a DEPS of its own
        subprocess.run(["rm", "-rf", "/tmp/vkd"], check=True)
        subprocess.run(["git", "init", "-q", "/tmp/vkd"], check=True)
        subprocess.run(["git", "-C", "/tmp/vkd", "fetch", "-q", "--depth=1", url, rev], check=True)
        ns = load(subprocess.check_output(["git", "-C", "/tmp/vkd", "show", "FETCH_HEAD:DEPS"], text=True))
        subs = ["spirv-cross/src"]
        if kind == "web":
            subs += ["glslang/src", "spirv-headers/src", "spirv-tools/src", "vulkan-headers/src"]
        for sub in subs:
            url, rev = ns["deps"][sub]["url"].format(**ns["vars"]).split("@")
            print(f"  - git: {url}\n    rev: {rev}\n    depth: 1\n    target_directory: engine/src/{path}/{sub}")
