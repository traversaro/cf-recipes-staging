"""Copy only the MuJoCo USD files from a staging install into the prefix.

Usage: python install_usd_files.py STAGE_ROOT DEST_ROOT
STAGE_ROOT/DEST_ROOT are the install prefixes (on Windows: <prefix>/Library).
"""
import fnmatch
import shutil
import sys
from pathlib import Path

stage, dest = Path(sys.argv[1]), Path(sys.argv[2])
patterns = [
    "lib/libmujoco_usd*", "lib/libusdMjcf*", "lib/libmjcPhysics*",
    "bin/mujoco_usd.dll", "bin/usdMjcf.dll", "bin/mjcPhysics.dll",
    "lib/mujoco_usd.lib", "lib/usdMjcf.lib", "lib/mjcPhysics.lib",
    "bin/mujoco_plugin/*usd_decoder*",
    "lib/mujoco-usd-resources/**",
    "include/mujoco/experimental/usd/**",
]
copied = 0
for f in sorted(stage.rglob("*")):
    if f.is_dir():
        continue
    rel = f.relative_to(stage).as_posix()
    if any(fnmatch.fnmatch(rel, p) for p in patterns):
        target = dest / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        if f.is_symlink():
            if target.exists() or target.is_symlink():
                target.unlink()
            target.symlink_to(f.readlink())
        else:
            shutil.copy2(f, target)
        print("installed", rel)
        copied += 1
    else:
        print("skipped  ", rel)
if copied == 0:
    sys.exit("no USD file found in the staging install")
