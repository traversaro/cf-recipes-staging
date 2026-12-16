#!/usr/bin/env python3
"""Print a variants file restricted to one row: select_variant.py FILE KEY=VALUE

Splits the variants of a recipe over CI jobs. Only handles the simple files in
this repository: lists, and `zip_keys` containing KEY.
"""

import subprocess
import sys

try:
    import yaml
except ImportError:  # not on every runner
    subprocess.check_call([sys.executable, "-m", "pip", "install", "-q", "--break-system-packages", "pyyaml"])
    import yaml

path, selection = sys.argv[1:]
key, value = selection.split("=", 1)
config = yaml.safe_load(open(path))
index = [str(v) for v in config[key]].index(value)
zipped = next((group for group in config.get("zip_keys", []) if key in group), [key])
for name in zipped:
    config[name] = [config[name][index]]
yaml.safe_dump(config, sys.stdout)
