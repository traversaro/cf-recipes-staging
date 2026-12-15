# Packaging flet (and its `web` extra) for conda-forge

Study and prototype for flet 1.1.4 (December 2026). CI: `.github/workflows/flet.yml`.

## Starting point

| PyPI | conda-forge today | Content |
|---|---|---|
| `flet` | yes, 1.1.4 | pure Python |
| `flet-cli`, `flet-platform-assets` | yes, 1.1.4 | pure Python |
| `flet-web` (`flet[web]`) | **no**; staged-recipes #31791 open since December 2025 | FastAPI server + **compiled Flutter web client** |
| `flet-desktop` (`flet[desktop]`) | **no** | launcher, downloads the native client on first use |

Three findings shape the design:

1. **flet runs `pip install` inside the conda environment.** When an app needs
   `flet-web` or `flet-desktop` and it is missing (or has another version),
   `flet/utils/pip.py` installs it with pip. With today's conda-forge `flet`,
   a web app silently adds pip copies of `flet-web`, `fastapi`, `starlette`,
   `uvicorn`, ... to the environment (reproduced).
2. **The `flet-web` sdist has no web client.** Upstream deletes it before building
   the sdist; only the wheel has it. A package built from the sdist, as in
   #31791, passes `import flet_web` and `pip check`, but every page is an
   HTTP 500 (reproduced with 1.1.4).
3. **conda-forge has no Flutter SDK** (only `dart-sdk`), and its
   [guidelines](https://conda-forge.org/docs/maintainer/guidelines/#compiled-objects)
   ask for compiled objects to be built from source in CI, with explicit
   approval for exceptions.

## `flet-web`: options

| Option | Result |
|---|---|
| A. sdist (#31791) | broken, see above |
| B. repackage the wheel | works; ~89 MB of compiled JS/WASM built elsewhere, incl. a Pyodide runtime and a Windows `python.exe`; needs an exception |
| **C. build the client with the Flutter SDK (chosen)** | works; 5 min in CI, tests included; only the Flutter engine files stay prebuilt |

### What option C does

* Sources: the PyPI sdist (Python part, with the released version and `flet ==`
  pin already stamped in), the GitHub tag (Dart sources, LICENSE) and the Flutter
  SDK archive, used only as a build tool (1.6 GB download, 2.5 GB unpacked).
* `flutter pub get --enforce-lockfile` downloads the Dart dependencies during the
  build: packages are checked against the sha256 in `pubspec.lock`; git
  dependencies (flet-dev forks) are locked by commit.
* Then the same steps as upstream's CI: `flutter build web --wasm` and the font
  post-processing of `flet_cli.utils.web_fonts`.
* **Check against the PyPI wheel** (`compare_with_wheel.py`, run in CI): 89 of the
  91 common files are bit-identical, including `main.dart.wasm`. `main.dart.js`
  has the same size with declarations in another order; `flutter_bootstrap.js`
  differs in the order of a hash list and a service worker version number.
* `noarch: python`, 17 MB (wheel: 30 MB).
* Licences: the Flutter build collects the notices of every Dart package and of the
  engine; they are shipped as `THIRD_PARTY_NOTICES`. Some Dart packages are MPL-2.0.

### Still prebuilt: needs approval

`web/canvaskit/` (CanvasKit, skwasm, wimp: Skia compiled to WASM) is copied from
the Flutter SDK (37 MB unpacked), as in every Flutter web app. Building it means
building the Flutter engine. This needs an exception from conda-forge/core; the
closest precedent is `dart-sdk`, a binary repackaging.

### Pyodide is left out

The wheel also bundles Pyodide (23 MB). The server mode (`flet run --web`,
`ft.run(view=WEB_BROWSER)`, ASGI) never uses it. `flet publish` deletes it (CDN
mode) or, with `--no-cdn`, calls `ensure_pyodide()`, which downloads the version
matching the app's Python when it is not there. Both modes are tested in CI. Only
effect: `flet publish --no-cdn` needs the network the first time.

### Dependencies

`fastapi-core` instead of `fastapi` (flet-web needs none of the extras),
`uvicorn-standard` for `uvicorn[standard]`, `flet ==version` (flet compares the
versions at run time).

As on PyPI, the served page loads CanvasKit from a Google CDN by default even
though it is bundled; `FLET_WEB_NO_CDN=1` or `no_cdn=True` uses the local copy.

## `flet` (changes to the feedstock)

* Patch: if flet was installed by conda (`INSTALLER` metadata), print the
  conda/pixi command instead of running pip. Written so that it can go upstream.
* `run_constraints` on `flet-web`, `flet-desktop` and `flet-cli` `==version`.

**Order matters:** `ft.run(main)` opens a native window by default and needs
`flet-desktop`. Merging the patch before `flet-desktop` is on conda-forge would
break the default mode for conda users who rely on the pip fallback today.

## `flet-desktop`

Pure Python launcher. It downloads the native client from the flet GitHub release
to `~/.flet/client` on first use (same as PyPI). On Linux that client needs the
system GTK 3 and `libEGL`.

### `flet-desktop-client` (experimental, linux-64)

The same client built from source against conda-forge `gtk3`, `libsecret`, ...
`flet-desktop` is patched to use it when installed, so nothing is downloaded.

* "Light" flavor, the upstream default on Linux: no flet-audio/video/rive.
* Still prebuilt: the Flutter engine, `libflutter_linux_gtk.so`.
* `libdartjni.so` is removed: it needs `libjvm.so` and is for Android.
* Not done: linux-aarch64 (Flutter publishes no arm64 Linux SDK archive, so the SDK
  must be assembled from git), macOS (needs Xcode), Windows (needs Visual Studio).

## What was verified

| | linux-64 | linux-aarch64 | osx-arm64 | win-64 |
|---|---|---|---|---|
| install with pixi, `pip check` | ✓ | ✓ | ✓ | ✓ |
| serve the client over HTTP | ✓ | ✓ | ✓ | ✓ |
| headless Firefox, no CDN: render, click reaches Python | ✓ | no Firefox package | ✓ | ✓ |
| `flet publish`, with and without CDN | ✓ | ✓ | ✓ | ✓ |
| native window, downloaded client | ✓ | ✓ | ✓ | ✓ |
| native window, client built from source | ✓ | – | – | – |

All packages but `flet-desktop-client` are noarch and built once on linux-64. osx-64
is not tested. `flet build` (mobile/desktop bundles) is not tested: it installs its
own Flutter SDK.

## Maintenance

* A release that changes Flutter (`.fvmrc`; e.g. 1.1.0) needs `flutter_version` and
  its sha256 updated by hand: the autotick bot will not know. `build.sh` stops with a
  clear message if they do not match.
* `flet`, `flet-cli`, `flet-platform-assets`, `flet-web` and `flet-desktop` are exact-pinned
  to each other, so they must be released together.
* Disk: roughly 7-8 GB (estimate) for the SDK archive, its unpacked cache and the work copy.

## Proposed path

1. staged-recipes: `flet-web` (replaces #31791) and `flet-desktop`, after asking
   `thewchan` (`flet`/`flet-cli` maintainer, author of #31791), who is listed as
   maintainer in the prototypes without having been asked yet.
2. Ask conda-forge/core about the prebuilt CanvasKit/skwasm files.
3. Then flet-feedstock: patch, `run_constraints`.
4. Upstream: the conda check in `flet/utils/pip.py`; LICENSE files in the sdists.
5. Optional: `flet-desktop-client`; the 21 extension packages (`flet-charts`, `flet-map`,
   `flet-video`, ...), none of which is on conda-forge. The web client already contains
   their Dart side, so web apps only need the Python packages.

## Open decisions

1. Accept the engine files as an exception (option C), or repackage the wheel (B).
2. Leave Pyodide out, or bundle it like the wheel.
3. Separate feedstocks (prototype), or one multi-output `flet` feedstock that avoids the
   window where the versions do not match.
4. Whether to pursue `flet-desktop-client` beyond linux-64.
