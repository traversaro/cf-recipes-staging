"""The C++ and the Python SDK in the same process. Run it with with_livekit_server.py.

Each SDK has its own livekit_ffi, of different versions: each has to use its own.
"""

import os
import re
import subprocess
import sys
from pathlib import Path

import pytest

BUILD = Path(__file__).parent / "build"
SUFFIX = {"win32": ".dll", "darwin": ".dylib"}.get(sys.platform, ".so")
ORDERS = ["c", "p", "cp", "pc", "pcp"]


def run(*command, **env):
    process = subprocess.run(
        command, cwd=Path(__file__).parent, env={**os.environ, **env}, timeout=200,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", errors="replace")
    return process.returncode, process.stdout


@pytest.mark.parametrize("order", ORDERS)
def test_python_process(order):
    status, output = run(sys.executable, "py_app.py", order, str(BUILD / f"cpp_side{SUFFIX}"))
    assert status == 0, output[-5000:]


@pytest.mark.parametrize("order", ORDERS)
def test_cpp_application(order):
    status, output = run(str(BUILD / "cpp_app"), order, PYTHONHOME=sys.prefix)
    assert status == 0, output[-5000:]


@pytest.mark.skipif(sys.platform != "linux", reason="symbols are global only on Linux")
@pytest.mark.parametrize("order", ["cp", "pc"])
def test_symbols(order):
    _, output = run(str(BUILD / "cpp_app"), order, PYTHONHOME=sys.prefix, LD_DEBUG="bindings")
    pairs = re.findall(r"binding file (\S*livekit_ffi\S*) \[0\] to (\S*livekit_ffi\S*) \[0\].* symbol `([^']*)'", output)
    assert pairs
    wrong = {symbol for a, b, symbol in pairs if os.path.realpath(a) != os.path.realpath(b)}
    assert not wrong, f"{len(wrong)} functions of one library run the code of the other"
