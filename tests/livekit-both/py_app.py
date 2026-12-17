"""A Python process that uses the Python SDK (p), and the C++ SDK in an extension (c).

Usage: py_app.py ORDER LIBRARY
"""

import ctypes
import os
import re
import sys

import psutil


def ffi_libraries():
    if sys.platform == "darwin":
        dyld = ctypes.CDLL(None)
        dyld._dyld_get_image_name.restype = ctypes.c_char_p
        paths = [dyld._dyld_get_image_name(i).decode() for i in range(dyld._dyld_image_count())]
    else:
        paths = [m.path for m in psutil.Process().memory_maps()]
    return sorted({os.path.realpath(p) for p in paths if re.search("livekit(_cpp)?_ffi", p)})


order, library = sys.argv[1:]
if sys.platform == "win32":
    os.add_dll_directory(os.path.join(sys.prefix, "Library", "bin"))
for side in order:
    if side == "c":
        status = ctypes.CDLL(os.path.abspath(library)).cpp_side()
        assert status == 0, f"C++ side: {status}"
    else:
        import py_side

        py_side.py_side()
print(*ffi_libraries(), sep="\n")
assert len(ffi_libraries()) == len(set(order)), "the two SDKs use the same livekit_ffi library"
