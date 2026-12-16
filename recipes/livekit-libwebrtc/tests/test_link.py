"""Compile and run test_link.cpp as webrtc-sys does, and check what the library exports"""

import os
import re
import shlex
import subprocess
import sys

milestone = sys.argv[1]
windows = sys.platform == "win32"
prefix = os.environ["CONDA_PREFIX"]
webrtc = os.path.join(prefix, "Library" if windows else "", "lib", "livekit-libwebrtc")


def run(*command, **kwargs):
    print("+", *command, flush=True)
    return subprocess.run(command, check=True, text=True, **kwargs).stdout


def flags(name):
    return shlex.split(os.environ.get(name, ""))


# the definitions are in the first line of these files
defines = set()
for name in ("webrtc.ninja", "desktop_capture.ninja"):
    with open(os.path.join(webrtc, name)) as f:
        defines.update(re.findall(r"-D\S+", f.readline()))
options = sorted(defines) + [f"-I{webrtc}/include", f"-I{webrtc}/include/third_party/abseil-cpp"]

if windows:
    run("clang-cl", "/nologo", "/MD", "/EHsc", "/std:c++20", "-w", *options, "tests/test_link.cpp",
        "/Fe:test_link.exe", "/link", f"/LIBPATH:{webrtc}/lib", "livekit-webrtc.lib")
    run("test_link.exe")
    imports = run("llvm-readobj", "--coff-imports", "test_link.exe", stdout=subprocess.PIPE)
    library = f"livekit-webrtc-{milestone}.dll"
    exports = run("llvm-readobj", "--coff-exports", f"{prefix}/Library/bin/{library}", stdout=subprocess.PIPE)
else:
    run(os.environ["CXX"], *flags("CXXFLAGS"), "-std=c++20", "-w", *options, "tests/test_link.cpp",
        "-o", "test_link", *flags("LDFLAGS"), f"-L{webrtc}/lib", "-llivekit-webrtc")
    run("./test_link")
    if sys.platform == "darwin":
        imports = run(os.environ["OTOOL"], "-L", "test_link", stdout=subprocess.PIPE)
        library = f"liblivekit-webrtc.{milestone}.dylib"
        exports = run(os.environ["NM"], "-gU", f"{prefix}/lib/{library}", stdout=subprocess.PIPE)
        # webrtc-sys also uses these classes
        assert "OBJC_CLASS_$_RTCDefaultVideoEncoderFactory" in exports
    else:
        imports = run(os.environ["READELF"], "-d", "test_link", stdout=subprocess.PIPE)
        library = f"liblivekit-webrtc.so.{milestone}"
        exports = run(os.environ["NM"], "-D", "--defined-only", f"{prefix}/lib/{library}", stdout=subprocess.PIPE)

# the runtime library has the milestone in its name, and does not export BoringSSL
assert library in imports, imports
assert "PeerConnection" in exports
private = re.findall(r"\b_?(?:SSL|EVP|CRYPTO|X509)_\w+", exports)
assert not private, private[:10]
