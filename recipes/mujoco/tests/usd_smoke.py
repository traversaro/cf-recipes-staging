"""Load a USD file through the MuJoCo USD decoder plugin (libmujoco-usd)."""
import os
import sys

import mujoco
import mujoco.usd  # noqa: F401  (python side of mujoco-usd)

path = sys.argv[1]
print("plugins dir:", mujoco.PLUGINS_DIR, sorted(os.listdir(mujoco.PLUGINS_DIR)))
spec = mujoco.MjSpec.from_file(path)
model = spec.compile()
print(f"{path}: nbody={model.nbody} ngeom={model.ngeom}")
assert model.ngeom > 0, "no geometry decoded from the USD file"
data = mujoco.MjData(model)
for _ in range(10):
  mujoco.mj_step(model, data)
print("USD smoke test OK")
