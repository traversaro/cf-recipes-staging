# Flutter from source for conda-forge

Flutter 3.47.9 (the version flet 1.1.4 needs), its engine, its web engine and
Pyodide, all compiled in CI from source. CI: `.github/workflows/flutter.yml`.

## Packages

| Recipe | Package | Content |
|---|---|---|
| `flutter-engine` | `flutter-engine-linux-{debug,profile,release}` | engine for Linux desktop apps, linux-64 and linux-aarch64, one package per runtime mode |
| `flutter-web-sdk` | `flutter-web-sdk` (noarch) | CanvasKit, skwasm, wimp (Skia in WebAssembly) and the Dart platform files for the web |
| `flutter` | `flutter` (noarch, Linux) | framework and `flutter` command |
| `pyodide-core` | `pyodide-core` (noarch) | CPython 3.14 in WebAssembly, micropip |
| `emscripten`, `binaryen` | | the two Emscripten versions the recipes above need, on conda-forge's LLVM |

`flutter` is enough for `flutter test`/`analyze`; Linux apps also need
`flutter-engine-linux-release` (and compilers, CMake, Ninja, pkg-config, GTK 3), web
apps `flutter-web-sdk`. Other targets (Android, iOS, macOS, Windows) stop with a
message: the command never downloads binaries.

## How

* **Engine**: the patches of the Debian package `flutter-engine` 3.47.9+ds1-3 (Emfox
  Zhou), that build it with the system libraries, with `/usr` replaced by the conda
  prefix, and one more (0021) for the libraries that Debian keeps but conda-forge has.
  The rest are the revisions pinned by Flutter's `DEPS`, fetched as pinned `git:`
  sources (`gen_sources.py` writes the list). One change to the patches: Debian's
  hard-code the revisions of 3.47.5, ours those of 3.47.9.
* **Web engine**: five of those patches. The third-party libraries are the bundled ones.
* **`flutter`**: own launcher, that needs no git checkout and works with a read-only
  installation; a small patch replaces the downloads with a check of the conda
  packages, and skips the search for new versions.
* **Dart**: conda-forge's `dart-sdk` 3.13.7. Its files are identical to those Flutter
  bundles, so they are not duplicated: `bin/cache/dart-sdk` is made of links.
* **Emscripten**: 3.1.70 (Flutter) on LLVM 20 and Binaryen 121, 5.0.3 (Pyodide) on
  LLVM 23 and Binaryen 127, in place of the binaries of the emsdk. One small patch
  each, for differences between the LLVM releases and the snapshots Emscripten uses.
* **Pyodide**: upstream's Makefile, with the sources in the recipe instead of
  downloaded and the conda-forge Emscripten, plus Pyodide's own patches to it.

## Vendored components of the Linux engine

From conda-forge: GTK, ICU, HarfBuzz, FreeType, Fontconfig, libpng, libjpeg-turbo,
libwebp, zlib, expat, glslang, SPIRV-Tools, SPIRV-Headers, Vulkan headers and loader,
FlatBuffers, RapidJSON, Abseil, shaderc, inja, nlohmann_json, VulkanMemoryAllocator, googletest.

Still compiled in:

| Component | Why |
|---|---|
| Skia | Flutter pins a commit of milestone 152; conda-forge's `libskia` is 143. Skia has no stable API or ABI between milestones. `libskia` also has no `skparagraph`/`skunicode`, and no Ganesh GL/Vulkan entry points; the engine uses them, and some headers of `src/`. It would take a Skia package made for Flutter and updated with it |
| Dart VM | part of the engine: runtime and `gen_snapshot` must match it exactly. `dart-sdk` ships no library |
| BoringSSL | `dart:io` uses its API, which OpenSSL does not have completely; no conda-forge package, and no stable ABI |
| SPIRV-Cross | only in `impellerc` (build tool). conda-forge's library exports the C API, the engine needs the C++ one: solvable in that feedstock, with the static libraries |
| Perfetto | tracing in the Dart VM; no conda-forge package |
| wuffs, libtess2 | small (image decoding in Skia; tessellation tool); no conda-forge package |

Debian keeps Skia, the Dart VM and BoringSSL too, for the same reason: no compatible
ABI, and the engine includes their internals.

In `flutter-web-sdk` everything is compiled in: conda-forge has no WebAssembly builds of
these libraries (emscripten-forge has some).

## Checks

The upstream test suites run in CI, in the recipes:

| Recipe | Suites | Passed |
|---|---|---|
| `flutter-engine` (debug, both architectures) | 20 C++ programs; `dart:ui` with `flutter_tester` | about 3,500 C++ tests and 49 Dart files, each run twice |
| `flutter` | framework, `flutter_test`, `flutter_localizations`, `flutter_driver`, `flutter_tools` (general) | about 27,000 tests |
| `pyodide-core` | Pyodide's, with Node.js | all but `tests/known_failures.txt`, that fail in the same way with the official release |
| `flet`, `flet-web`, `flet-desktop` | flet's | all but those that need other flet extensions |

Not run: the 122 C++ tests that need a GPU API (with Impeller, GL or Vulkan), 4 that
compare text or emoji with images made with other font libraries, 4 whose images are
for x86_64 (`upstream_tests_excluded.txt` has the list and the reasons); the integration
tests of `flutter_tools`; the suites for browsers. `flutter test` skips the comparison
with Flutter's reference images, that it downloads: see below.

**Reference images** (by hand, linux-64, all the tests of the framework that have one).
With `FREETYPE_PROPERTIES=truetype:interpreter-version=35` all match but six: three that
fail in the same way with Google's engine, and three rounded shapes with 3 to 26
different pixels out of 4.3 million. Without it, about 60 differ in rows of pixels at
the edges of the text. So the cause is FreeType's subpixel hinting, on in conda-forge's
library: text can look slightly different from an app built with Google's engine.

**A bug found by these tests.** With libstdc++ instead of the bundled libc++,
`abs(x)` of a `float` in the engine was the `abs(int)` of C, that is 0 for 0.97. The
bounds of blurs in rotated or skewed layers were too small (blur cut at the edges); the
code of Impeller's rounded shapes uses `abs` in the same way. Debian's patch 0002, where our build with libstdc++ comes
from, hides the warning, so its package probably has the same bug (not checked on its
binaries, not reported yet). Fixed here: the patch includes `stdlib.h`, not `cstdlib`.

Also checked:

* `flutter create`, `analyze` and `test` of a new app, from a read-only installation and
  without changes to it. `build web` and `build linux` with the real apps below.
* `flutter-web-sdk` against Google's: Dart files identical, WebAssembly files within
  0.05 % in size. `flutter.js` differs (newer esbuild).
* Real apps: `flet-web` (see [flet.md](flet.md)) and the Linux client of flet.

## Still prebuilt

* `dart-sdk`: conda-forge repackages Google's binaries. This is the main gap: Debian,
  for instance, builds Dart from source.
* Build tools only, not shipped: npm packages with binaries (Closure Compiler in
  Emscripten).
* Data: Material Icons and Roboto fonts (Flutter's `fonts.zip`).
* Pyodide's lock file lists the binary packages of the Pyodide project (numpy, ...):
  applications download them from its CDN at run time, as with the upstream build.

## Not done

* Android, iOS, macOS and Windows targets, and the `flutter` command outside Linux.
* `flutter run -d chrome` and hot reload were not tested, nor was DevTools.

## Before proposing to conda-forge

1. `emscripten` and `binaryen` already have feedstocks: 3.1.70 and 5.0.3 would be
   branches there, to agree with their maintainers. The recipes here only list those
   maintainers because they are copies of the feedstocks' recipes.
2. `flutter-engine` and `flutter-web-sdk` share patches and scripts: one feedstock for
   both may be simpler.
3. Each Flutter release needs the Dart version, the revisions in patch 0011, the
   sources (`gen_sources.py`), `flutter.version.json` and `pubspec.lock` updated; the
   autotick bot does not do that.
