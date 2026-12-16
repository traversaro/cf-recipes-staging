"""Print the `source:` entries of the WebRTC components pinned by its DEPS file.

Usage: python webrtc_sources.py DEPS
"""

import sys

# What the build needs with the options of build_webrtc.sh, out of the ~60 repositories of DEPS
COMPONENTS = """
build
buildtools
testing
tools
third_party
third_party/boringssl/src
third_party/libsrtp
third_party/libyuv
third_party/perfetto
third_party/libvpx/source/libvpx
third_party/nasm
""".split()

ns = {"Str": str}
ns["Var"] = lambda name: ns["vars"].get(name, "")
exec(open(sys.argv[1]).read(), ns)

for path in COMPONENTS:
    dep = ns["deps"]["src/" + path]
    url, rev = (dep if isinstance(dep, str) else dep["url"]).split("@")
    print(f"  - git: {url}\n    rev: {rev}\n    depth: 1\n    target_directory: webrtc/{path}")
