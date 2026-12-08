# cf-recipes-staging

Staging area for conda-forge recipes that are developed and validated here
(GitHub Actions + rattler-build, against the current conda-forge global pinning)
before being proposed to `conda-forge/staged-recipes` or to the feedstocks.

| Recipe | Version | Target | Status |
|---|---|---|---|
| [`recipes/ggml`](recipes/ggml) | 1.2.0 | staged-recipes #35671 (new feedstock `ggml`) | builds + tests on linux-64, linux-aarch64, osx-arm64, win-64; CUDA 12.9 on demand |
| [`recipes/llama.cpp`](recipes/llama.cpp) | 1.1.1 | llama.cpp-feedstock #153 | builds + tests (tiny inference, solver/upgrade tests) on the 4 platforms |
| [`recipes/whisper.cpp`](recipes/whisper.cpp) | 1.9.6 | whisper.cpp-feedstock #20 | builds + real transcription test on the 4 platforms, on the external ggml and libllama |
| [`recipes/mujoco`](recipes/mujoco) | 4.1.0 | mujoco-feedstock (supersedes #145/#147/#148) | core + USD outputs; Studio/Filament not done yet |

## CI

`.github/workflows/build.yml` builds, per platform (linux-64, linux-aarch64,
osx-arm64, win-64):

1. `ggml` (all outputs, tests included);
2. `llama.cpp` and `whisper.cpp`, against the ggml packages of step 1 (artifact
   used as a local channel);
3. `mujoco`, independently.

After each build `scripts/check_outputs.py` prints the file manifest of every
package and **fails if the same file is shipped by two different packages**
(e.g. a vendored ggml or libllama), and `scripts/test_solver.py` checks the
llama.cpp SemVer transition with pixi (fresh install, upgrade from `llama.cpp
12767`, `llama-cpp` alias, conflicts with old vendoring builds).

The conda-forge global pinning is fetched at run time
(`scripts/prepare_pinning.py`). The CUDA 12.9 ggml variant is slow and only
built on `workflow_dispatch` with `cuda: true`. MuJoCo is built for a single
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
* MuJoCo Studio/Filament (not done yet). What was found in 4.1.0:
  * conda-forge `filament` 1.81.1 has shared libraries, `Filament::` CMake
    targets (`filament`, `image`, `ktxreader`, ...) and `matc`; MuJoCo fetches
    Filament rc/1.81.0 and uses in-tree targets `filament`/`image`/`ktxreader`
    and the `matc` executable: needs a `MUJOCO_USE_SYSTEM_FILAMENT` patch to
    `cmake/third_party_deps/filament.cmake` + `src/render/filament`.
  * Dear ImGui (with the SDL2/OpenGL3 backends), ImPlot and the fonts
    (Atkinson Hyperlegible Mono/Next, Font Awesome) are fetched at configure
    time: they can become extra recipe sources (+ `FETCHCONTENT_SOURCE_DIR_*`),
    unless the conda-forge `imgui`/`implot` packages ship the backends.
  * `libwebp` and `sdl2` are on conda-forge (Studio links `SDL2::SDL2-static`,
    to be patched to `SDL2::SDL2`).
  * the Studio Python extensions (`mujoco._render_filament`,
    `mujoco.studio._studio`, `...dear_imgui`, `...implot`) link the static
    `mujoco_studio_platform` library, which `libmujoco` would have to install
    (or the studio output builds it itself);
  * the upstream `mujoco-studio` distribution depends on `mujoco-studio-wasm`,
    the browser client of the web viewer, built with Emscripten: either an
    Emscripten-built noarch output or a decision to ship Studio without the web
    viewer.
