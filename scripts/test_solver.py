"""Solver/upgrade tests for the llama.cpp 1.x SemVer transition and ggml coexistence.

Uses pixi workspaces with the freshly built local channel plus conda-forge,
with channel priority disabled so that the solver really has to compare the
old rolling conda-forge builds (e.g. llama.cpp 12767) with the new ones.

Usage: python test_solver.py OUTPUT_DIR PLATFORM [OLD_LLAMA_VERSION]
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

out_uri = Path(sys.argv[1]).resolve().as_uri()
platform = sys.argv[2]
old = sys.argv[3] if len(sys.argv) > 3 else "12767"


def run(cmd, cwd):
    print("+", " ".join(cmd), flush=True)
    return subprocess.run(cmd, cwd=cwd, check=True, text=True, capture_output=True).stdout


def workspace(deps: dict) -> Path:
    d = Path(tempfile.mkdtemp(prefix="solver-"))
    deps_toml = "\n".join(f'"{k}" = "{v}"' for k, v in deps.items())
    (d / "pixi.toml").write_text(
        f"""[workspace]
name = "solver-test"
channels = ["{out_uri}", "conda-forge"]
platforms = ["{platform}"]
channel-priority = "disabled"

[dependencies]
{deps_toml}
"""
    )
    return d


def installed(d: Path) -> dict:
    pkgs = json.loads(run(["pixi", "list", "--json"], d))
    return {p["name"]: p for p in pkgs}


def version_of(p: dict) -> str:
    return p["version"]


failures = []


def check(cond, msg):
    print(("PASS: " if cond else "FAIL: ") + msg, flush=True)
    if not cond:
        failures.append(msg)


# 1. Fresh install of the user-facing packages picks the new 1.x builds, and
#    llama.cpp + whisper.cpp share a single ggml.
d = workspace({"llama.cpp": "*", "whisper.cpp": "*"})
run(["pixi", "install"], d)
pk = installed(d)
check(version_of(pk["llama.cpp"]).startswith("1!1."), f"fresh llama.cpp is epoch 1 ({version_of(pk['llama.cpp'])})")
check("libggml" in pk and "libllama" in pk, "libggml and libllama installed as separate packages")
check(pk.get("ggml", {}).get("build", "").startswith("cpu_"), "CPU ggml variant selected without __cuda")
print(run(["pixi", "run", "llama-cli", "--version"], d))
print(run(["pixi", "run", "whisper-cli", "--help"], d)[:500])

# 2. Upgrade from an old rolling build
d = workspace({"llama.cpp": f"=={old}"})
try:
    run(["pixi", "install"], d)
    check(version_of(installed(d)["llama.cpp"]) == old, f"old llama.cpp {old} installable")
    text = (d / "pixi.toml").read_text().replace(f'"llama.cpp" = "=={old}"', '"llama.cpp" = "*"')
    (d / "pixi.toml").write_text(text)
    run(["pixi", "update"], d)
    pk = installed(d)
    check(version_of(pk["llama.cpp"]).startswith("1!1."), f"upgrade {old} -> {version_of(pk['llama.cpp'])}")
except subprocess.CalledProcessError as e:
    print(e.stdout, e.stderr)
    check(False, f"upgrade from llama.cpp {old}")

# 3. Epoch-free alias selects the matching epoch build
d = workspace({"llama-cpp": "1.*"})
run(["pixi", "install"], d)
pk = installed(d)
check(version_of(pk["llama.cpp"]) == "1!" + version_of(pk["llama-cpp"]), "llama-cpp X.Y.Z -> llama.cpp 1!X.Y.Z")

# 4. Old vendoring builds cannot be co-installed with the new libggml
d = workspace({"libggml": "*", "llama.cpp": f"=={old}"})
r = subprocess.run(["pixi", "install"], cwd=d, text=True, capture_output=True)
check(r.returncode != 0, "libggml conflicts with old llama.cpp that vendored ggml")

if failures:
    print("\nFAILURES:\n  " + "\n  ".join(failures))
    sys.exit(1)
print("\nAll solver tests passed")
