# Packaging LiveKit for conda-forge

Study and prototype, December 2026. CI: `.github/workflows/livekit.yml`.

First stage: the media server, the Python SDK and the C++ SDK.

## Starting point

### Other distributions (December 2026)

| | Server | `libwebrtc` | Python SDK | C++ SDK |
|---|---|---|---|---|
| nixpkgs | `livekit` 1.14.0, from source | **`livekit-libwebrtc`** M137, from source, shared | no (only `livekit-api`, `-protocol`) | no |
| openSUSE Tumbleweed | no | **`livekit-libwebrtc`** M137, from source, shared | no | no |
| Arch (AUR) | `livekit` 1.14.0, from source | no | `python-livekit` 1.3.0, with the prebuilt `liblivekit_ffi.so` | no |
| Homebrew | `livekit` 1.14.0, from source | - | - | - |
| Gentoo (GURU overlay) | `livekit` 1.13.11, from source | no | no | no |
| ALT, OpenMandriva | `livekit` 1.13.11 / 1.14.0, from source | no | no | no |
| Debian, Ubuntu, Fedora, Alpine | no | no | no | no |
| vcpkg, Conan, Spack | no | vcpkg `webrtc`: Google's WebRTC, static, without LiveKit's patches | - | no |
| **conda-forge** | no | **no** | `livekit` 1.3.0, on the prebuilt `libwebrtc.a` | no |

* **Server**: the same everywhere, `go build ./cmd/server`. Homebrew and NixOS also
  start the server in their tests.
* **SDKs**: both are a thin layer on the same Rust library, `livekit-ffi`, and that on
  `libwebrtc`. Building WebRTC is the whole difficulty. nixpkgs and openSUSE did it for
  the Zed editor; both link it as a shared library and replace bundled codecs by the
  system ones. openSUSE's `README.SUSE-maint` documents the problems well.
* Nobody packages the C++ SDK, and nobody has a Python SDK built from source.

### The current `livekit` package

[livekit-feedstock](https://github.com/conda-forge/livekit-feedstock) compiles the Rust
code, but:

1. `webrtc-sys`, one of its crates, **downloads LiveKit's `libwebrtc.a`** from a GitHub
   release while compiling, without a checksum. So most of the native code in the
   package, FFmpeg, BoringSSL and the codecs included, is
   [a binary that conda-forge did not build](https://conda-forge.org/docs/maintainer/guidelines/#compiled-objects).
2. FFmpeg and libsoxr, both **LGPL**, are linked statically, but the package says
   `Apache-2.0` and has neither the LGPL text nor the licences of `libwebrtc.a`.
3. It only tests that the module can be imported.

## Strategy

```
livekit-server (Go)                          new feedstock
   |  used by the tests of both SDKs
   ├── livekit      Python SDK, with WebRTC M150    existing livekit-feedstock
   └── liblivekit   C++ SDK, with WebRTC M150       new feedstock livekit-client-sdk-cpp
```

| Recipe | Version | Platforms | Target |
|---|---|---|---|
| [`recipes/livekit-server`](../recipes/livekit-server) | 1.14.0 | linux-64, linux-aarch64, osx-64, osx-arm64, win-64 | staged-recipes |
| [`recipes/livekit`](../recipes/livekit) | 1.3.0 | the same, as the current package | livekit-feedstock |
| [`recipes/liblivekit`](../recipes/liblivekit) | 1.13.2 | linux-64, linux-aarch64, osx-64, osx-arm64, win-64 | staged-recipes |

### Names

* `livekit-server`, not `livekit` as in the other distributions: here, as on PyPI,
  `livekit` is the Python SDK. It is the name of the executable and of the Docker image.
* `liblivekit` for the C++ SDK: the name of the library, and the usual `lib<name>` /
  `<name>` pair for C++ and Python. The feedstock has the name of the upstream
  repository.

### WebRTC

* **There is no `libwebrtc` package: each SDK compiles its own copy from source** and
  links it statically into `livekit_ffi`. The C++ interface changes with every commit, so a
  package would only fit releases of the two SDKs with the same WebRTC, and the static library
  is only an intermediate file that is not installed. The current releases do use the same one
  (M150): the sources, the patches and `build_webrtc.*` are identical in the two recipes.
* The price is compiling about 2300 C++ files in both feedstocks, for each release and
  platform. With the tests a build takes 30-40 minutes on Linux and osx-arm64, about 65 on
  Windows and 100-150 on osx-64.
* **Sources**: the `webrtc-sdk` fork with the patches of LiveKit. Of the ~60 repositories of
  a WebRTC checkout 10 are enough. GitHub sources are archives with a sha256; the others
  are git commits, because googlesource.com archives are not reproducible.
* **Libraries from conda-forge**: FFmpeg, OpenH264, libvpx, libaom, dav1d and Opus.
  Upstream bundles them. Still bundled: Abseil, BoringSSL, libsrtp (a fork), libyuv,
  perfetto, pffft and rnnoise; `build_webrtc.sh` says why. On Windows also libvpx, that
  conda-forge does not have there.
* **No screen and camera capture**: `livekit-ffi` does not offer it, so X11, PipeWire,
  libdrm, libgbm and libjpeg are not needed. The linker already dropped this code.
* Rust only exports its own functions: BoringSSL stays private and cannot clash
  with OpenSSL in the same process.
* **libstdc++ on both sides**. Since M150 upstream uses Chromium's libc++, because its
  library may be linked with any version of libstdc++. Here both sides use the same one.
* **Clang on all platforms** for WebRTC and the crate that uses it: `absl::Status` is
  `trivial_abi`, which changes the calling convention and which GCC and MSVC ignore.

### SDKs

* Each SDK also has its own `livekit_ffi`. Its version does not follow the versions of the
  SDKs: each release contains the commit of `rust-sdks` that it pins (now 0.17.0 in the C++
  SDK and 0.14.0 in the Python SDK). From July to mid December 2026 the two latest releases
  had the same version on 42 of 171 days.
* One copy for both would not work in a single process anyway: the library has one callback
  for the events, and the SDK that starts last gets the events of both. When this happened by
  accident the process ended with `FFI Panic`.
* So the two copies have to stay apart. With the names of upstream they were mixed: on Windows
  and macOS the C++ SDK used the library of the Python SDK if that was loaded first, and on
  Linux 163 functions of the Python library ran the code of the C++ one in an application
  linked to `liblivekit`. The fix is only in the C++ SDK, so it also works with the packages of
  PyPI. There:
  * the library is called `livekit_cpp_ffi`, and its 4 C functions `livekit_cpp_ffi_*`;
  * on Linux the 399 functions of the bridge between Rust and WebRTC, that the `cxx` crate
    generates with fixed names, are not exported. Nothing uses them from outside, but `rustc`
    has no option for this: [`linker.sh`](../recipes/liblivekit/linker.sh) removes them from the
    list that it gives to the linker.

  Mangled Rust functions, WebRTC and BoringSSL are not exported by any of the two.
  [`tests/livekit-both`](../tests/livekit-both) makes calls with both SDKs in one process.
* libsoxr comes from conda-forge. Rust crates are linked statically as usual, with their
  licences collected by `cargo-bundle-licenses`.
* C++: Protobuf, Abseil, spdlog, nlohmann_json and GoogleTest from conda-forge instead
  of `FetchContent`. The patch only adds options, it can go upstream.
* Python: one build for all Python versions, as today (the library is loaded with
  `ctypes`).

### Upstream tests

The recipes build only if these pass. Upstream's unit tests of WebRTC need another ~50
repositories and do not run; the tests of the SDKs use it for calls between two clients.

| Recipe | Tests |
|---|---|
| `livekit-server` | The whole Go test suite with a Redis server, including the tests with several nodes; then the package is started and asked for a room. On Windows the `-short` suite. |
| `livekit` | All of `tests/rtc` and `livekit-rtc/tests`, against `livekit-server`. |
| `liblivekit` | Unit and integration tests, against `livekit-server`; then a program is built with the package and started. |

Results in the CI:

| | linux-64 | linux-aarch64 | osx-64 | osx-arm64 | win-64 |
|---|---|---|---|---|---|
| `livekit-server`, Go packages with tests | 35 | 35 | 35 | 35 | 33 (`-short`) |
| `livekit` | 218 passed, 19 skipped | 218 passed, 19 skipped | 231 passed, 3 skipped | 234 passed, 3 skipped | 231 passed, 6 skipped |
| `liblivekit`, unit | 359 passed, 5 skipped | 359 passed, 5 skipped | 364 passed | 364 passed | 363 passed, 1 skipped |
| `liblivekit`, integration | 68 passed | 68 passed | 65 passed | 68 passed | 68 passed |
| Both SDKs in one process | 12 passed | 12 passed | 10 passed | 10 passed | 10 passed |

The tests that do not run are listed by name with the reason in the recipes:

* C++ `PlatformAudioIntegrationTest.*`: needs sound devices. The unit tests and the Python
  tests for them skip themselves on Linux, and run on macOS.
* C++ `DefineDuplicateSchemaFails`: expects an error that the server no longer returns
  for a replaced schema (livekit 1.14.0); upstream tests this release with 1.13.3.
* C++ `ServerDeletedRoomDisconnectsAndTearsDownLocally`: calls `lk`, the LiveKit CLI, that
  is not on conda-forge.
* C++ `PublishesAndReceivesFramesEndToEnd/MultiPacket`: sends data frames of 196 kB, in 13
  packets that are not sent again if they are lost. It failed in 4 of 14 runs on linux-64: in
  the one with a log all the 298 frames arrived without the last packets (8 to 11 of 13). It
  never failed on a local machine (120 runs). Three other tests send encrypted frames of this
  size: they are skipped only on osx-64, where they failed in 2 of 4 runs for the same reason.
  The variant of the test with small frames runs everywhere.
* Python, on osx-64, `test_e2ee_per_participant` and `test_e2ee_shared_key` (encrypted
  video): they change the key and wait 15 s for the receivers to report it. On a loaded
  machine the report does not always arrive: they failed 4 times of 48 with the current
  conda-forge package and 8 of 48 with this one, with the same message, and once 4 times in
  a row in the CI. They pass on the other platforms. One early build had a segmentation
  fault in one of these tests; it did not come back in 360 runs of these tests and 30 of
  the complete suite.
* Python, on osx-64: `test_full_reconnect_preserves_local_publication_object` publishes a
  video of 2x2 pixels. If WebRTC scales it down for a slow machine the width is 0, and it
  aborts. Other tests that fail there are repeated up to 3 times.
* Server, on Windows: tests that depend on Unix file modes, error codes or the clock
  resolution.
* Server: the tests that start Docker containers.
* Server: `TestFirstAnswerMissedDuringICERestart` and `TestForwardSampleBuffer_Concurrent`
  depend on timing. With the unmodified upstream sources they failed in 2 of 8 runs and, on
  a loaded machine, in 74 of 600.

## Review comments that shaped the recipes

| Comment in staged-recipes | Here |
|---|---|
| No binary repackaging ([#33612](https://github.com/conda-forge/staged-recipes/pull/33612), [#31888](https://github.com/conda-forge/staged-recipes/pull/31888), [#31023](https://github.com/conda-forge/staged-recipes/pull/31023)) | `libwebrtc` is compiled; this is the reason for most of the work |
| Sources with a hash, devendor what is easy, run a subset of the upstream tests ([#34661](https://github.com/conda-forge/staged-recipes/pull/34661)) | Archives with sha256 except googlesource.com; codecs, libsoxr, Protobuf, spdlog from conda-forge; the bundled copies are not downloaded |
| Shared libraries, CFEP-18 ([#33973](https://github.com/conda-forge/staged-recipes/pull/33973)) | `liblivekit` and `liblivekit_cpp_ffi`; no static library is installed |
| `x.x.x` if upstream promises no stable ABI ([#32986](https://github.com/conda-forge/staged-recipes/pull/32986), [#32688](https://github.com/conda-forge/staged-recipes/pull/32688)) | `run_exports` of `liblivekit` |
| Leave dependencies to `run_exports` ([#31131](https://github.com/conda-forge/staged-recipes/pull/31131), [#27832](https://github.com/conda-forge/staged-recipes/pull/27832)) | No library is listed in `run` |
| Compare names with Repology ([#34470](https://github.com/conda-forge/staged-recipes/pull/34470)) | See [Names](#names) |
| Explain how to update secondary sources ([#32039](https://github.com/conda-forge/staged-recipes/pull/32039), [#33093](https://github.com/conda-forge/staged-recipes/pull/33093)) | Comment at the top of each recipe |
| `package_contents` and `cmake-package-check` ([#33164](https://github.com/conda-forge/staged-recipes/pull/33164), [#31340](https://github.com/conda-forge/staged-recipes/pull/31340)) | `liblivekit`, with `--targets` |
| `pip_check: true` ([#33164](https://github.com/conda-forge/staged-recipes/pull/33164)) | `livekit` |
| `$CMAKE_ARGS`, plain `build.sh` ([#35894](https://github.com/conda-forge/staged-recipes/pull/35894)) | `liblivekit` |
| Patches instead of custom logic ([#32693](https://github.com/conda-forge/staged-recipes/pull/32693)) | All source changes are patches |

## Order of submission

1. `livekit-server`: independent, and the tests of the SDKs need it.
2. `livekit-feedstock`: agree first with its maintainer (@xhochy). Before this, the
   missing licence texts of the current package can be fixed on their own.
3. `liblivekit`.

Upstream:

* `client-sdk-cpp`: the CMake options of `0001-use-system-dependencies.patch`.
* `rust-sdks`: system libraries for WebRTC and libsoxr, and the install
  name on macOS. Without the last one `liblivekit.dylib` loads `liblivekit_ffi.dylib` from the build directory.
* `client-sdk-cpp` and `python-sdks`: different names for their `livekit_ffi` and its functions.
* `rust-sdks`: do not export the 399 functions of the `cxx` bridge, only `livekit_ffi` itself
  uses them. And several callbacks, so that one library can serve both SDKs.
* `livekit`: the two tests that depend on timing.

## Not done

* `livekit-cli` (`lk`), `livekit-egress`, `livekit-ingress`.
* Hardware video codecs on Linux: VA-API is compiled but not tested. NVIDIA is off, as in
  the current package: it needs the CUDA headers while compiling.
