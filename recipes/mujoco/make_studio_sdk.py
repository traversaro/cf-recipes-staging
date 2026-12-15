"""Assemble the "Studio platform SDK" that python/studio/setup.py builds against.

Mirrors install_studio_platform() of upstream's .github/workflows/build_steps.sh,
but the third party libraries (filament, SDL2, libwebp, ...) are the conda-forge
shared libraries found in the prefix, so only MuJoCo's own static archives
(studio platform, filament renderer, Dear ImGui, ImPlot) are collected here.

Usage: python make_studio_sdk.py BUILD_DIR SRC_DIR PREFIX SDK_DIR
"""
import os
import shutil
import sys
from pathlib import Path

build, src, prefix, sdk = (Path(p) for p in sys.argv[1:5])
win = sys.platform == "win32"
lib_prefix = prefix / "Library" if win else prefix
tp = src / "third_party"

if sdk.exists():
  shutil.rmtree(sdk)
(sdk / "lib").mkdir(parents=True)
(sdk / "include").mkdir()


def copy_headers(src_dir: Path, dst_dir: Path):
  for f in src_dir.rglob("*"):
    if f.suffix in (".h", ".inl") and f.is_file():
      t = dst_dir / f.relative_to(src_dir)
      t.parent.mkdir(parents=True, exist_ok=True)
      shutil.copy2(f, t)


# 1. MuJoCo's static archives from the Studio build tree
for f in build.rglob("*"):
  if f.is_file() and (f.suffix == ".a" or (f.suffix == ".lib" and f.name != "mujoco.lib")):
    if "-subbuild" in str(f):
      continue
    shutil.copy2(f, sdk / "lib" / f.name)
    print("archive", f.name)

# 2. libmujoco from the prefix (the libmujoco package)
if win:
  shutil.copy2(lib_prefix / "lib" / "mujoco.lib", sdk / "lib" / "mujoco.lib")
else:
  for f in (lib_prefix / "lib").glob("libmujoco*"):
    if f.name.startswith(("libmujoco.so", "libmujoco.")) and "usd" not in f.name:
      os.symlink(f, sdk / "lib" / f.name)

# 3. headers
shutil.copytree(lib_prefix / "include" / "mujoco", sdk / "include" / "mujoco")
copy_headers(src / "studio", sdk / "include" / "mujoco" / "studio")
copy_headers(src / "src" / "experimental", sdk / "include" / "mujoco" / "experimental")
copy_headers(src / "src" / "render", sdk / "include" / "mujoco" / "render")
imgui = tp / "dear_imgui"
for f in imgui.glob("im*.h"):
  shutil.copy2(f, sdk / "include" / f.name)
(sdk / "include" / "misc" / "cpp").mkdir(parents=True)
shutil.copy2(imgui / "misc" / "cpp" / "imgui_stdlib.h", sdk / "include" / "misc" / "cpp")
(sdk / "include" / "backends").mkdir()
for b in ("imgui_impl_sdl2.h", "imgui_impl_opengl3.h"):
  shutil.copy2(imgui / "backends" / b, sdk / "include" / "backends")
for f in (tp / "implot").glob("implot*.h"):
  shutil.copy2(f, sdk / "include" / f.name)
shutil.copytree(lib_prefix / "include" / "SDL2", sdk / "include" / "SDL2")

# 4. assets (fonts + compiled Filament materials), staged by mujoco_studio_assets
assets = next(p for p in build.rglob("assets") if (p / "fontawesome-webfont.ttf").exists())
shutil.copytree(assets, sdk / "assets")
print("Studio SDK assembled in", sdk)
