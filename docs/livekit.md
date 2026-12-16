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
livekit-libwebrtc-devel ── livekit-libwebrtc<N>    |  new feedstock
   |                                               |
   ├── livekit      Python SDK                     |  existing livekit-feedstock
   └── liblivekit   C++ SDK                        |  new feedstock livekit-client-sdk-cpp
```

| Recipe | Version | Target |
|---|---|---|
| [`recipes/livekit-server`](../recipes/livekit-server) | 1.14.0 | staged-recipes |
| [`recipes/livekit-libwebrtc`](../recipes/livekit-libwebrtc) | 150.0.20261013 | staged-recipes |
| [`recipes/livekit-libwebrtc-144`](../recipes/livekit-libwebrtc-144) | 144.0.20260512 | branch of the livekit-libwebrtc feedstock |
| [`recipes/livekit`](../recipes/livekit) | 1.3.0 | livekit-feedstock |
| [`recipes/liblivekit`](../recipes/liblivekit) | 1.9.0 | staged-recipes |

### Names

* `livekit-server`, not `livekit` as in the other distributions: here, as on PyPI,
  `livekit` is the Python SDK. It is the name of the executable and of the Docker image.
* `liblivekit` for the C++ SDK: the name of the library, and the usual `lib<name>` /
  `<name>` pair for C++ and Python. The feedstock has the name of the upstream
  repository.
* `livekit-libwebrtc`: as in nixpkgs and openSUSE. The files do not use the generic name
  `libwebrtc`.

### livekit-libwebrtc

* **From source**, from the `webrtc-sdk` fork with the patches of LiveKit. Of the ~60
  repositories of a WebRTC checkout 10 are enough. GitHub sources are archives with a
  sha256; the others are git commits, because googlesource.com archives are not
  reproducible.
* **Shared library** (CFEP-18), 17 MB. Upstream only has a static one, which is linked
  here as a whole.
* **System libraries** for FFmpeg, OpenH264, libvpx, libaom, dav1d, Opus, libjpeg-turbo
  and zlib. Still bundled: Abseil, BoringSSL, libsrtp (a fork), libyuv, perfetto, pffft
  and rnnoise; `build.sh` says why.
* **Only WebRTC's C++ interface is exported**. BoringSSL stays private, so it cannot
  clash with OpenSSL in the same process. openSUSE renames its symbols and links twice
  for that; with an explicit list of exported symbols it is not needed.
* **libstdc++ on both sides**. Since M150 upstream uses Chromium's libc++, because
  `std::span` is in the interface and its layout differs between versions of libstdc++,
  and a static library may meet any version. On conda-forge both sides use the same one.
* **Clang on Linux** for the library and its users: `absl::Status` is `trivial_abi`,
  which changes the calling convention and which GCC ignores.
* **The milestone is in the name of the runtime package** (`livekit-libwebrtc150`, like
  `libllvm21`): the last C++ SDK uses M144 and the last Python SDK M150, and this way
  they can be in one environment. The interface changes with every commit, so the
  run export is pinned to `x.x.x`.

### SDKs

* Each SDK has its own `liblivekit_ffi`: the protocol between the two is internal, and
  the current releases need different versions (0.14.0 and 0.12.75). A shared
  `livekit-ffi` package would make the SDKs mutually exclusive.
* libsoxr comes from conda-forge. Rust crates are linked statically as usual, with their
  licences collected by `cargo-bundle-licenses`.
* C++: Protobuf, Abseil, spdlog, nlohmann_json and GoogleTest from conda-forge instead
  of `FetchContent`. The patch only adds options, it can go upstream.
* Python: one build for all Python versions, as today (the library is loaded with
  `ctypes`).

### Upstream tests

The recipes build only if these pass:

| Recipe | Tests |
|---|---|
| `livekit-server` | The whole Go test suite with a Redis server, including the tests with several nodes; then the package is started and asked for a room. On Windows the `-short` suite. |
| `livekit-libwebrtc` | Link and run a program that creates a peer connection factory. Upstream's unit tests need another ~50 repositories; the SDK tests cover it. |
| `livekit` | All of `tests/rtc` and `livekit-rtc/tests`, against `livekit-server`. |
| `liblivekit` | Unit and integration tests, against `livekit-server`; then a program is built with the package and started. |

Results in the CI:

| | linux-64 | linux-aarch64 | osx-arm64 | win-64 |
|---|---|---|---|---|
| `livekit-server`, Go packages with tests | 35 | 35 | 35 | 33 (`-short`) |
| `livekit` | 218 passed, 19 skipped | 218 passed, 19 skipped | 234 passed, 3 skipped | - |
| `liblivekit`, unit | 352 passed, 5 skipped | 352 passed, 5 skipped | 357 passed | - |
| `liblivekit`, integration | 60 passed | 60 passed | 60 passed | - |

The tests that do not run are listed by name with the reason in the recipes:

* C++ `PlatformAudioIntegrationTest.*`: needs sound devices. The unit tests and the Python
  tests for them skip themselves on Linux, and run on macOS.
* C++ `DefineDuplicateSchemaFails`: expects an error that the server no longer returns
  for a replaced schema (livekit 1.14.0); upstream tests this release with 1.13.3.
* C++ `ServerDeletedRoomDisconnectsAndTearsDownLocally`: calls `lk`, the LiveKit CLI, that
  is not on conda-forge.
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
| Shared libraries, CFEP-18 ([#33973](https://github.com/conda-forge/staged-recipes/pull/33973)) | `liblivekit-webrtc`, `liblivekit`, `liblivekit_ffi`; no static library is installed |
| `x.x.x` if upstream promises no stable ABI ([#32986](https://github.com/conda-forge/staged-recipes/pull/32986), [#32688](https://github.com/conda-forge/staged-recipes/pull/32688)) | `run_exports` of `livekit-libwebrtc-devel` and `liblivekit` |
| Leave dependencies to `run_exports` ([#31131](https://github.com/conda-forge/staged-recipes/pull/31131), [#27832](https://github.com/conda-forge/staged-recipes/pull/27832)) | No library is listed in `run` |
| Compare names with Repology ([#34470](https://github.com/conda-forge/staged-recipes/pull/34470)) | See [Names](#names) |
| Explain how to update secondary sources ([#32039](https://github.com/conda-forge/staged-recipes/pull/32039), [#33093](https://github.com/conda-forge/staged-recipes/pull/33093)) | Comment at the top of each recipe |
| `package_contents` and `cmake-package-check` ([#33164](https://github.com/conda-forge/staged-recipes/pull/33164), [#31340](https://github.com/conda-forge/staged-recipes/pull/31340)) | `liblivekit`, with `--targets` |
| `pip_check: true` ([#33164](https://github.com/conda-forge/staged-recipes/pull/33164)) | `livekit` |
| `$CMAKE_ARGS`, plain `build.sh` ([#35894](https://github.com/conda-forge/staged-recipes/pull/35894)) | `liblivekit` |
| Patches instead of custom logic ([#32693](https://github.com/conda-forge/staged-recipes/pull/32693)) | All source changes are patches |

## Order of submission

1. `livekit-server`: independent, and the tests of the SDKs need it.
2. `livekit-libwebrtc`, with M150. After the merge, a branch of the feedstock for M144.
3. `livekit-feedstock`: agree first with its maintainer (@xhochy). Before this, the
   missing licence texts of the current package can be fixed on their own.
4. `liblivekit`.

Upstream:

* `client-sdk-cpp`: the CMake options of `0001-use-system-dependencies.patch`.
* `rust-sdks`: shared WebRTC, system libsoxr, and the install name on macOS. Without the
  last one `liblivekit.dylib` loads `liblivekit_ffi.dylib` from the build directory.
* `livekit`: the two tests that depend on timing.

## To decide

* M144 only exists for the C++ SDK. When client-sdk-cpp moves to M150, the second
  recipe can be dropped: waiting for that avoids the branch.
* Windows and osx-64: the current `livekit` package has builds for both, `livekit-libwebrtc`
  does not yet. Until then either these builds keep the prebuilt library, or the update of
  the feedstock waits.

## Not done

* `livekit-libwebrtc` and the SDKs on Windows and osx-64.
* `livekit-cli` (`lk`), `livekit-egress`, `livekit-ingress`.
* Hardware video codecs on Linux: VA-API is compiled but not tested. NVIDIA is off, as in
  the current package: it needs the CUDA headers while compiling.
