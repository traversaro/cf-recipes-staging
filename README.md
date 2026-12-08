# cf-recipes-staging

Prototype conda-forge recipes, iterated here before they are proposed to
`conda-forge/staged-recipes` or to the relevant feedstock.

## CasADi 3.8 with Uno (prototype, December 2026)

Implements steps 2 and 3 of the plan in
[cvanaret/Uno#600](https://github.com/cvanaret/Uno/issues/600#issuecomment-6463608198):
package native Uno, then CasADi 3.8 split into multiple outputs with Uno
enabled. Step 1 (BQPD) is not done.

| Recipe | Target | Status (linux-64, local rattler-build) |
|---|---|---|
| [`recipes/libuno`](recipes/libuno) | new package (staged-recipes) | builds, C API functional test passes |
| [`recipes/casadi`](recipes/casadi) | `conda-forge/casadi-feedstock` | builds, all 9 outputs pass their tests (see below) |

Only linux-64 was built. `bld.bat`/`build-casadi.bat` and the macOS selectors
are written but **untested**.

### `libuno` 2.9.3

* Native shared library + C API headers (`include/uno`), built with HiGHS,
  sequential MUMPS + METIS and (Unix) SPRAL; HSL is loaded at runtime via
  `dlopen` (`HSL_RUNTIME_LOADING=ON`), as in CasADi's own Uno build.
* Patch: adds `VERSION`/`SOVERSION` (`libuno.so.2.9`); upstream has none.
  `run_exports` pins `x.x` because Uno has no documented ABI policy.
* No BQPD (not on conda-forge). Consequence, verified on HS015: the `ipopt`
  and `filterslp` presets work; `filtersqp`/`funnelsqp` fail on nonconvex
  problems because HiGHS rejects nonconvex QP subproblems.
* `unopy` is not built yet. Upstream compiles the Uno sources a second time
  into the Python extension instead of linking `libuno`, so a `libuno` + `unopy`
  single recipe needs an upstream CMake change (or a patch). Versions also
  differ (Uno 2.9.3 vs unopy 0.4.17).
* Source is `git` + tag because GitHub archive downloads for cvanaret/Uno
  were blocked from the prototyping workspace: switch to `url` + `sha256`
  before submitting.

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
  comment in `recipe.yaml`). Two new patches, both to upstream:
  * `FindUNO`: CasADi calls `find_package(UNO)` but ships `Finduno.cmake`,
    so an external Uno is never found on case-sensitive file systems.
  * Uno 2.9 statuses: CasADi 3.8.2 targets a fork of Uno 2.7.2; with
    upstream Uno 2.9 only `UNO_UNBOUNDED` (now `UNO_DIVERGING_ITERATE`/
    `UNO_UNBOUNDED_OBJECTIVE`) breaks. All 34 C API functions CasADi
    uses exist in 2.9.3, and the fork's features (SPRAL include dir,
    HSL runtime loading, optional OpenMP) are upstream.
* `WITH_EXAMPLES=OFF`: 3.8.2 otherwise installs ~25 demo executables with
  generic names (`race_car`, `rosenbrock`, ...) into `bin/`, some linking
  the IPOPT plugin. 3.7.2 shipped only `casadi-cli`.
* ONNX / ONNX Runtime: **not enabled** in this prototype (`WITH_ONNX=OFF`).

### What was verified (linux-64)

* Every output's test passes: `libcasadi` (`cmake-package-check casadi::casadi`),
  `casadi-core` (imports on CPython 3.11 and 3.14, `pip check`, symbolic AD,
  qpOASES/qrqp/sqpmethod solves, no external plugin present), each plugin
  (expected solution of a QP/NLP/linear system), `casadi-uno` (HS015 via the
  `ipopt` and `filterslp` presets), `casadi` (all of the above, the IPOPT
  `ipopt_nl.py` test and the SPRAL `OMP_*` regression test of casadi-feedstock#93).
  Plugin test environments resolved CPython 3.13 and 3.15, so the single abi3
  build was also exercised there.
* File ownership: no file in two outputs, no staged file left out.
* No overlinking/overdepending warnings; plugin run requirements are only
  `libcasadi` plus their own solver library.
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
6. New output names need admin-requests registration: `libcasadi`,
   `casadi-core`, `casadi-ipopt`, `casadi-osqp`, `casadi-proxqp`,
   `casadi-mumps`, `casadi-fatrop`, `casadi-uno`.

### Not done

BQPD; `unopy`; ONNX/ONNX Runtime outputs; macOS/Windows/aarch64/ppc64le
builds; cross-compilation; FATROP on Windows; FATROP/BLASFEO fix
casadi#4488 (after 3.8.2, not backported); deepbind runtime `os.environ`
case; MATLAB loading; global pinning migration for 3.8.

### Building locally

```sh
# conda-forge pinning for the variant config
rattler-build build --recipe recipes/libuno -m <pinning>/conda_build_config.yaml --output-dir output
rattler-build build --recipe recipes/casadi -m <pinning>/conda_build_config.yaml --output-dir output
```

`libuno` must be built first: rattler-build uses the output directory as a
channel, which is how the CasADi build finds it.
