"""flet-web/-desktop/-cli are missing here: flet must say which conda package to
install, and must not `pip install` it into the environment."""

import contextlib
import io
import subprocess

import flet.utils.pip as fp
import flet.version


def no_install(*args, **kwargs):
    raise AssertionError(f"flet tried to install a package: {args}")


subprocess.call = no_install

for name, ensure in [
    ("flet-web", fp.ensure_flet_web_package_installed),
    ("flet-desktop", fp.ensure_flet_desktop_package_installed),
    ("flet-cli", fp.ensure_flet_cli_package_installed),
]:
    err = io.StringIO()
    try:
        with contextlib.redirect_stderr(err):
            ensure()
    except SystemExit as e:
        assert e.code == 1, e.code
    else:
        raise AssertionError(f"{name} is unexpectedly installed")
    assert f"conda-forge {name}=={flet.version.flet_version}" in err.getvalue()
    print("OK:", err.getvalue().strip())
