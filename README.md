# cf-recipes-staging

Staging area for conda-forge recipes that are developed and validated here
(GitHub Actions + rattler-build, against the current conda-forge global pinning)
before being proposed to `conda-forge/staged-recipes` or to the feedstocks.

| Recipe | Version | Target | Status |
|---|---|---|---|
| [`recipes/ggml`](recipes/ggml) | 1.2.0 | staged-recipes #35671 (new feedstock `ggml`) | builds + tests on linux-64, linux-aarch64, osx-arm64, win-64; CUDA 12.9 on demand (validated: run 48130650771, ~3.5 h) |
| [`recipes/llama.cpp`](recipes/llama.cpp) | 1.1.1 | llama.cpp-feedstock #153 | builds + tests (tiny inference, solver/upgrade tests) on the 4 platforms |
| [`recipes/whisper.cpp`](recipes/whisper.cpp) | 1.9.6 | whisper.cpp-feedstock #20 | builds + real transcription test on the 4 platforms, on the external ggml and libllama |
| [`recipes/mujoco`](recipes/mujoco) | 4.1.0 | mujoco-feedstock (supersedes #145/#147/#148) | core, USD and Studio/Filament outputs (web viewer WASM client not packaged yet) |
| [`recipes/flet-web`](recipes/flet-web) | 1.1.4 | staged-recipes (supersedes #31791) | web client and Pyodide built from source; tested on the 4 platforms, see [docs/flet.md](docs/flet.md) |
| [`recipes/flet`](recipes/flet) | 1.1.4 | flet-feedstock | no `pip install` at run time |
| [`recipes/flet-desktop`](recipes/flet-desktop) | 1.1.4 | staged-recipes | launcher |
| [`recipes/flet-desktop-client`](recipes/flet-desktop-client) | 1.1.4 | experimental | Linux client built from source, linux-64 and linux-aarch64 |
| [`recipes/flutter`](recipes/flutter), [`flutter-engine`](recipes/flutter-engine), [`flutter-web-sdk`](recipes/flutter-web-sdk) | 3.47.9 | staged-recipes | Flutter from source for Linux and web apps, see [docs/flutter.md](docs/flutter.md) |
| [`recipes/pyodide-core`](recipes/pyodide-core) | 314.0.7 | staged-recipes | Pyodide from source |
| [`recipes/emscripten`](recipes/emscripten), [`binaryen`](recipes/binaryen) | 3.1.70, 5.0.3 / 127 | branches of the feedstocks | versions needed by Flutter and Pyodide |
| [`recipes/libuno`](recipes/libuno) | 2.9.3 | staged-recipes (new feedstock `libuno`, Uno#600) | builds + C API solve test on the 4 platforms |
| [`recipes/casadi`](recipes/casadi) | 3.8.2 | casadi-feedstock (supersedes #147) | split outputs, abi3, `casadi-uno`; all output tests pass on the 4 platforms |
| [`recipes/livekit-server`](recipes/livekit-server) | 1.14.0 | staged-recipes (new feedstock) | LiveKit media server, see [docs/livekit.md](docs/livekit.md) |
| [`recipes/livekit-libwebrtc`](recipes/livekit-libwebrtc), [`livekit-libwebrtc-144`](recipes/livekit-libwebrtc-144) | 150.0, 144.0 | staged-recipes (new feedstock, with a branch) | WebRTC from source for the LiveKit SDKs; not on Windows |
| [`recipes/livekit`](recipes/livekit) | 1.3.0 | livekit-feedstock | Python SDK without prebuilt libraries; not on Windows yet |
| [`recipes/liblivekit`](recipes/liblivekit) | 1.9.0 | staged-recipes (new feedstock) | C++ SDK; not on Windows yet |

## CI

`.github/workflows/flutter.yml` builds Flutter, Pyodide and flet, on the `flutter*`
branches and on demand.

`.github/workflows/livekit.yml` builds the LiveKit recipes on pull requests and on demand.

`.github/workflows/build.yml` builds, per platform (linux-64, linux-aarch64,
osx-arm64, win-64):

1. `ggml` (all outputs, tests included);
2. `llama.cpp` and `whisper.cpp`, against the ggml packages of step 1 (artifact
   used as a local channel);
3. `mujoco`, independently.
4. `libuno` then `casadi` (in the same job: the CasADi build uses that `libuno`),
   independently. CasADi is abi3, so it is built once (`python_min`), not per
   Python version.

After each build `scripts/check_outputs.py` prints the file manifest of every
package and **fails if the same file is shipped by two different packages**
(e.g. a vendored ggml or libllama), and `scripts/test_solver.py` checks the
llama.cpp SemVer transition with pixi (fresh install, upgrade from `llama.cpp
12767`, `llama-cpp` alias, conflicts with old vendoring builds).

The conda-forge global pinning is fetched at run time
(`scripts/prepare_pinning.py`). The CUDA 12.9 ggml variant is slow (~3.5 h for all conda-forge GPU
architectures on a standard runner) and only built on `workflow_dispatch` with
`cuda: true`. Last validation: `libggml-cuda` depends on `__cuda`, `cuda-cudart`,
`libcublas` and `cuda-version 12.9.*`; NVML is only dlopened (`cuda-nvml-dev` is a
build-time header dependency with its run_exports ignored). MuJoCo is built for a single
Python version (`ci/variants/staging.yaml`) to keep CI time reasonable.

To reproduce a build locally:

```bash
python scripts/prepare_pinning.py ci/pinning
rattler-build build -r recipes/ggml -m ci/pinning/conda_build_config.yaml -m recipes/ggml/variants.yaml -c conda-forge
```

## ggml / llama.cpp / whisper.cpp design

* **ggml** outputs: `libggml` (core runtime: `libggml`, `libggml-base`),
  `libggml-devel` (headers, CMake/pkg-config files, linker symlinks / import
  libraries), `libggml-cpu`, `libggml-blas`, `libggml-vulkan`, `libggml-cuda`,
  `libggml-metal` (dynamically loaded backends) and the `ggml` metapackage (all
  backends of the variant). `libggml` is the *complement* of the other outputs
  (`files: include: ["**"], exclude: [...]`), so a file newly installed by
  upstream is never silently dropped.
* Run export `pin_subpackage('libggml', upper_bound='x')` (upstream SemVer
  policy since 1.0.0); backends are exact-pinned to the `libggml` they were
  built with (the backend interface is not covered by the public ABI policy).
* `GGML_BACKEND_DL=ON` + `GGML_CPU_ALL_VARIANTS=ON`: the best CPU variant is
  selected at runtime (x86-64: x64 ... sapphirerapids; aarch64: armv8.0 ...
  armv9.2; Apple: m1/m2_m3/m4), also in CUDA builds.
* **Relocation**: `GGML_BACKEND_DIR` is *not* set (it bakes the build prefix
  into libggml, see FaridSafi's analysis in staged-recipes #35671).
  `patches/0002-search-dynamic-backends-next-to-libggml.patch` makes
  `ggml_backend_load_all()` also search the directory of the libggml shared
  library itself (`dladdr` / `GetModuleHandleEx`), and installs the backend
  modules next to libggml on Unix. This is independent of the executable
  location and of `CONDA_PREFIX`; it is a good upstream candidate.
  The `ggml-smoke` test program is built *outside* the prefix with only
  `libggml-devel` + `libggml-cpu`, run with `CONDA_PREFIX` unset, and fails if no
  CPU device (or a required backend such as BLAS) is registered; it also runs a
  matmul on the CPU backend and prints the selected CPU features.
* Variant build strings as in the llama.cpp feedstock (`cpu_mkl_*`,
  `cpu_openblas_*`, `cpu_accelerate_*`, `cuda129_*`, `cuda134_*`), CUDA variants
  with build number +200 so that they are preferred when `__cuda` is present;
  `libggml-cuda` requires `__cuda`, so it is never selected on CPU-only machines.
* **llama.cpp**: built with `LLAMA_USE_SYSTEM_GGML=ON` against the CPU variant of
  `libggml-devel`: since all backends are dynamically loaded, llama.cpp itself
  has no BLAS/CUDA variants anymore. Outputs: `libllama` (`libllama`, `libmtmd`),
  `libllama-devel`, `llama.cpp` (version `1!1.1.1`, tools and server, complement
  of the other outputs, depends on the `ggml` metapackage so the CUDA/Vulkan/Metal
  backends come in as before) and `llama-cpp` (epoch-free alias, `noarch:
  generic`, `llama.cpp ==1!<version>`).
* **whisper.cpp**: `WHISPER_USE_SYSTEM_GGML=ON` and `WHISPER_USE_SYSTEM_LLAMA=ON`
  (whisper.cpp 1.9.6 otherwise fetches llama.cpp for `whisper-talk-llama` and
  installs a second `libllama`, caught by the overlap check). Vulkan support
  comes for free from `libggml-vulkan`.

## MuJoCo 4.x design (work in progress)

* Patches of the 3.x feedstock rebased on 4.1.0 and regrouped by topic
  (`recipes/mujoco/patches`), plus:
  * `0008`: build the USD libraries against a system OpenUSD (the upstream build
    targets the PyPI `usd-core` wheels: pre-C++11 libstdc++ ABI, `python3.lib`
    forwarding, copies all OpenUSD libraries into the install prefix);
  * `0009`: the conda-forge `ld64` mishandles `mujoco.unexported_symbols` (new in
    4.x) and hides the public `mj*` API on macOS.
* Outputs: `libmujoco`, `mujoco-samples`, `mujoco-simulate`, `mujoco-core`
  (new upstream core bindings; no copy of libmujoco/headers/plugins in
  site-packages), `mujoco-python` (compatibility metapackage), `mujoco-mjx`,
  `mujoco-sysid`, `libmujoco-usd` + `mujoco-usd` (see below), `mujoco`.
* USD: `libmujoco-usd` contains `libmujoco_usd`, `libusdMjcf`, `libmjcPhysics`,
  `bin/mujoco_plugin/usd_decoder_plugin` (auto-loaded by the Python bindings and
  simulate like the other plugins) and `lib/mujoco-usd-resources` (registered by
  `libmujoco_usd` relative to its own location); it is built against the
  conda-forge `openusd` (hence Python specific) and does not modify or ship
  `libmujoco`. `mujoco-usd` is the upstream `mujoco-usd` Python distribution
  without bundled native libraries. The test decodes a `.usda` file through the
  plugin and steps the compiled model.
* Elasticity was folded into the engine upstream; the new `package_uri` plugin
  is installed with the others in `bin/mujoco_plugin`.
* MarchingCubeCpp (single header, not on conda-forge) is a second source, so the
  C++ build needs no network.

## CasADi 3.8 with Uno design

Implements steps 2 and 3 of the plan in
[cvanaret/Uno#600](https://github.com/cvanaret/Uno/issues/600#issuecomment-6463608198):
package native Uno, then CasADi 3.8 split into multiple outputs with Uno
enabled. Step 1 (BQPD) is not done.

`libuno` must be built before `casadi`: CI builds both in the same job and the output
directory is used as a local channel.

### `libuno` 2.9.3

* Native shared library + C API headers (`include/uno`), built with HiGHS,
  sequential MUMPS + METIS and (Linux only: no conda-forge build elsewhere) SPRAL; HSL is loaded at runtime via
  `dlopen` (`HSL_RUNTIME_LOADING=ON`), as in CasADi's own Uno build.
* Patch: adds `VERSION`/`SOVERSION` (`libuno.so.2.9`); 2.9.3 has none.
  `run_exports` pins `x.x` because Uno has no documented ABI policy.
  Upstream `main` added a SOVERSION on 8 Dec 2026 (cvanaret/Uno#1115), but
  **major only** (`libuno.so.2`): drop the patch at the next release, and
  agree with upstream whether 2.x minor releases keep the C ABI (if so, the
  run export can become `x`).
* No BQPD (not on conda-forge). Consequence, verified on HS015: the `ipopt`
  and `filterslp` presets work; `filtersqp`/`funnelsqp` fail on nonconvex
  problems because HiGHS rejects nonconvex QP subproblems.
* `unopy` is not built yet. Upstream compiles the Uno sources a second time
  into the Python extension instead of linking `libuno`, so a `libuno` + `unopy`
  single recipe needs an upstream CMake change (or a patch). Versions also
  differ (Uno 2.9.3 vs unopy 0.4.17).
* Windows: compiled with clang-cl (MSVC ABI) because MSVC v143 rejects
  Uno 2.9.3 (alternative tokens `and`/`or`/`not` without `/permissive-`, then
  a fold expression in `BlockSystem.hpp`); no OpenMP (FindOpenMP also
  requires it for flang); no SPRAL; the MPI stubs of conda-forge's
  `mumps-seq` live in `mumps_common`, which is passed as `MUMPS_MPISEQ_LIBRARY`.
* macOS: no SPRAL (`libspral` is only built for Linux on conda-forge).

### `casadi` 3.8.2 outputs

| Output | Content | Depends on |
|---|---|---|
| `libcasadi` | `libcasadi`, headers, CMake config, `casadi-cli`, built-in plugins (qpOASES, sqpmethod, qrqp, ipqp, lapack*, csparse, sundials, tinyxml, ...). **Catch-all**: owns every file no other output claims | BLAS/LAPACK, tinyxml2 |
| `casadi-core` | Python bindings only, **abi3**, `python.version_independent` | `libcasadi` (exact), numpy |
| `casadi-ipopt` | `casadi_nlpsol_ipopt` | `libcasadi`, ipopt |
| `casadi-osqp` | `casadi_conic_osqp` | `libcasadi`, libosqp |
| `casadi-proxqp` | `casadi_conic_proxqp` | `libcasadi`, proxsuite (+ `eigen-abi` only here) |
| `casadi-mumps` | `casadi_linsol_mumps` | `libcasadi`, mumps-seq (direct) |
| `casadi-fatrop` | FATROP NLP + conic plugins (Unix) | `libcasadi`, libfatrop, libblasfeo |
| `casadi-uno` | `casadi_nlpsol_uno` | `libcasadi`, `libuno` (no `unopy`) |
| `casadi` | compatibility aggregate: same solvers as 3.7.2 | core + ipopt/osqp/proxqp/mumps/fatrop |

Plugins are exact-pinned to `libcasadi`, so C++ users of a plugin do not get
Python. Headers of each plugin (`include/casadi/interfaces/<plugin>`) go with
the plugin. Each plugin test checks that the plugin computes the expected
solution, not only that `has_*` returns true. The `casadi-core` test also
asserts that no external-solver plugin leaked into the minimal install.

Feedstock-level changes versus 3.7.2:

* **abi3**: CasADi 3.8 supports `Py_LIMITED_API` (upstream ships `cp311-abi3`
  wheels). The recipe builds only in the `is_python_min` job, so each
  output is built once per platform: no duplicated python-independent
  plugin artifacts across Python jobs. Verified importing on 3.11, 3.14 and 3.15.
* **Patches**: all five 3.7.2 patches are upstream or obsolete (see the
  comment in `recipe.yaml`). Three new patches, all to upstream:
  * `FindUNO`: CasADi calls `find_package(UNO)` but ships `Finduno.cmake`,
    so an external Uno is never found on case-sensitive file systems (Linux).
    The patch falls back to the lower-case module instead of renaming the
    file (a rename applied as a patch breaks on case-insensitive macOS/Windows).
  * Uno 2.9 statuses: CasADi 3.8.2 targets a fork of Uno 2.7.2; with
    upstream Uno 2.9 only `UNO_UNBOUNDED` (now `UNO_DIVERGING_ITERATE`/
    `UNO_UNBOUNDED_OBJECTIVE`) breaks. All 34 C API functions CasADi
    uses exist in 2.9.3, and the fork's features (SPRAL include dir,
    HSL runtime loading, optional OpenMP) are upstream.
  * Windows: the imported target of an external Uno was `SHARED IMPORTED`
    with only `IMPORTED_LOCATION`, so linking failed (`uno-NOTFOUND`) because
    `Finduno.cmake` finds the import library; now `UNKNOWN IMPORTED`.
* `WITH_EXAMPLES=OFF`: 3.8.2 otherwise installs ~25 demo executables with
  generic names (`race_car`, `rosenbrock`, ...) into `bin/`, some linking
  the IPOPT plugin. 3.7.2 shipped only `casadi-cli`.
* ONNX / ONNX Runtime: **not enabled** in this prototype (`WITH_ONNX=OFF`).

### What was verified (CI: linux-64, linux-aarch64, osx-arm64, win-64)

* Every output's test passes: `libcasadi` (`cmake-package-check casadi::casadi`),
  `casadi-core` (imports on CPython 3.11 and 3.14, `pip check`, symbolic AD,
  qpOASES/qrqp/sqpmethod solves, no external plugin present), each plugin
  (expected solution of a QP/NLP/linear system), `casadi-uno` (HS015 via the
  `ipopt` and `filterslp` presets), `casadi` (all of the above, the IPOPT
  `ipopt_nl.py` test and the SPRAL `OMP_*` regression test of casadi-feedstock#93).
  Plugin test environments resolved CPython 3.13 and 3.15, so the single abi3
  build was also exercised there.
  FATROP is not built on Windows (as in 3.7.2), so `casadi-fatrop` and its
  test are Unix only.
* File ownership: no file in two outputs (`scripts/check_outputs.py` in CI);
  locally, also no staged file left out.
* No overlinking/overdepending warnings on Linux/macOS; plugin run
  requirements are only `libcasadi` plus their own solver library. On
  Windows rattler-build reports "overdepending against libcasadi" for the
  plugins (it does not map `casadi.dll` back to `libcasadi`; to check) and
  resolves `python3.dll` to the runner's own Python (CI artifact).
* Relocation: `casadi-core` + `casadi-uno` installed into a fresh, longer
  prefix, run without activation (`CONDA_PREFIX` unset) from an unrelated
  directory: Uno solves, IPOPT is correctly absent; RPATHs are `$ORIGIN/`.

### Decisions to confirm

1. `libcasadi` + Python-only `casadi-core` (native/Python split). The handover
   lists it as an option, not a decision; with abi3 it is also what makes
   the version-independent Python package contain only `site-packages`.
2. `casadi-uno` is opt-in (not pulled by `casadi`).
3. `casadi`'s `run_exports` constrain `libcasadi` (x.x), not the plugins.
4. Upstream 3.8.2 still has `PACKAGE_SO_VERSION "3.7"`, so the 3.8 library is
   `libcasadi.so.3.7`. The recipe keeps the major.minor pin; ask upstream
   whether this is intentional before relying on the SONAME.
5. `casadi.tools.structure3` was **removed upstream** in 3.8 (merged into
   `casadi.tools.structure`); the old regression import is replaced.
6. Windows toolchain of `libuno` (clang-cl), or fix Uno upstream for MSVC.
7. New output names need admin-requests registration: `libcasadi`,
   `casadi-core`, `casadi-ipopt`, `casadi-osqp`, `casadi-proxqp`,
   `casadi-mumps`, `casadi-fatrop`, `casadi-uno`.

### Not done

BQPD; `unopy`; ONNX/ONNX Runtime outputs; osx-64, linux-ppc64le and
cross-compilation; FATROP on Windows; FATROP/BLASFEO fix
casadi#4488 (after 3.8.2, not backported); deepbind runtime `os.environ`
case; MATLAB loading; global pinning migration for 3.8.

## Open points (to be agreed with the maintainers)

* ggml: whether `libggml` (variant independent content) should be built once
  instead of per variant; HIP/ROCm backend; `GGML_RPC`.
* llama.cpp: `cvector-generator`, `export-lora` and `convert-llama2c-to-ggml` are
  not built upstream with `GGML_BACKEND_DL=ON` (they call backend symbols
  directly). The server UI is downloaded by upstream CMake
  (`LLAMA_USE_PREBUILT_UI`, sha256-verified).
* llama.cpp: users that pinned `llama.cpp=*=cuda*` now need `ggml=*=cuda*`.
* rattler-build 0.81 reports "overlinking" against libraries shipped in the
  *same* output for outputs inheriting from a staging cache (e.g. libggml ->
  libggml-base); harmless, but would fail with `error_overlinking: true`.
* MuJoCo USD: in 4.x the USD support is no longer compiled into `libmujoco`; it
  lives in separate libraries (`libmujoco_usd`, `libusdMjcf`, `libmjcPhysics`,
  `usd_decoder_plugin`) and in the separate `mujoco-usd` Python distribution.
  The two-variant `libmujoco` design discussed in mujoco-feedstock #113/#129 is
  therefore probably not needed anymore: a `libmujoco-usd` + `mujoco-usd` pair of
  outputs depending on `openusd` looks sufficient. To be confirmed.
* MuJoCo Studio (`mujoco-studio`): the Filament renderer, the Studio platform
  library and the `mujoco_studio` executable are built against the conda-forge
  `filament` (shared libraries, `Filament::` targets, `matc`), `sdl2`, `libwebp`
  and `libabseil` (`recipes/mujoco/conda_studio_deps.cmake` maps them to the
  target names MuJoCo's `FetchPackage()` checks for). Dear ImGui and ImPlot are
  built from source at the commits pinned by MuJoCo (with its own CMake files,
  as the SDL2/OpenGL3 backends are needed) and the fonts are single-file recipe
  sources, so the build needs no network. The upstream `mujoco-studio` Python
  distribution is then built against a "Studio SDK" assembled like upstream's
  `install_studio_platform` (`recipes/mujoco/make_studio_sdk.py`). Assets go to
  `share/mujoco/studio/assets` (patch 0011 adds that location to the lookup).
  Tests: extension imports, `pip check`, `mujoco-studio --help`, assets; no
  rendering test yet (needs a GL/Vulkan context).
* Not packaged yet: `mujoco-studio-wasm`, the browser client of the web viewer.
  It is optional at runtime (`web_server.py` disables the browser client when the
  module is missing) and is dropped from the `mujoco-studio` metadata. Building
  it needs Emscripten 4.0.10 (conda-forge has `emscripten` 4.0.9) and Filament
  built from source for WASM; it would be a `noarch: python` output.
