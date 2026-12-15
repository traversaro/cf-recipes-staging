"""Serve a Flet app and check the web client over HTTP (no browser needed).

Importing flet_web is not enough: it also succeeds when the compiled client is
missing, as in a package built from the PyPI sdist.
"""

import importlib.metadata
import socket
import subprocess
import threading
import time
import urllib.request

import uvicorn


def no_install(*args, **kwargs):
    raise AssertionError(f"flet tried to install a package at run time: {args}")


# flet runs `pip install flet-web==X` when flet_web is missing or does not match
subprocess.call = no_install

import flet as ft  # noqa: E402
import flet.version  # noqa: E402
import flet_web.version  # noqa: E402

assert flet_web.version.version == flet.version.flet_version
assert importlib.metadata.version("flet-web") == flet.version.flet_version


def main(page: ft.Page):
    page.add(ft.Text("hello"))


app = ft.run(main, export_asgi_app=True, no_cdn=True)
with socket.socket() as s:
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
server = uvicorn.Server(uvicorn.Config(app, host="127.0.0.1", port=port))
threading.Thread(target=server.run, daemon=True).start()
while not server.started:
    time.sleep(0.1)


def get(path):
    with urllib.request.urlopen(f"http://127.0.0.1:{port}/{path}", timeout=60) as r:
        return r.headers["Content-Type"], r.read()


ctype, body = get("")
assert "text/html" in ctype, ctype
assert b"flet.noCdn=true" in body, body[:2000]

for path, want_type, magic in [
    ("main.dart.wasm", "application/wasm", b"\0asm"),
    # text/javascript, or application/javascript from the Windows registry
    ("main.dart.mjs", "javascript", None),
    ("main.dart.js", "javascript", None),
    ("flutter_bootstrap.js", "javascript", None),
    ("canvaskit/canvaskit.wasm", "application/wasm", b"\0asm"),
    ("canvaskit/chromium/canvaskit.wasm", "application/wasm", b"\0asm"),
    ("canvaskit/skwasm.wasm", "application/wasm", b"\0asm"),
    ("assets/FontManifest.json", "application/json", None),
    ("assets/fonts/roboto.woff2", None, b"wOF2"),
]:
    ctype, body = get(path)
    assert want_type is None or want_type in ctype, (path, ctype)
    assert magic is None or body.startswith(magic), (path, body[:8])
    assert len(body) > 100, (path, len(body))
    print("OK", path, ctype, len(body))

server.should_exit = True
