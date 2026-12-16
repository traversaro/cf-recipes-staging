"""Open a Flet app in a native window and wait until the client connects.

Not a recipe test: it downloads the client from GitHub and needs a display.
"""

import os
import subprocess
import threading

import flet as ft


def no_install(*args, **kwargs):
    raise AssertionError(f"flet tried to install a package at run time: {args}")


subprocess.call = no_install


def fail():
    print("ERROR: the client never connected", flush=True)
    os._exit(1)


timer = threading.Timer(240, fail)
timer.daemon = True
timer.start()


def main(page: ft.Page):
    page.add(ft.Text("hello"))
    print(f"OK: client connected, platform={page.platform}, web={page.web}", flush=True)
    os._exit(0)


ft.run(main)
# ft.run() returns normally when the client dies, e.g. for a missing library
print("ERROR: the client exited before connecting", flush=True)
os._exit(1)
