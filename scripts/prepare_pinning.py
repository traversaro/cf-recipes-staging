"""Fetch the current conda-forge global pinning and adapt it for local rattler-build use.

The file must keep the name conda_build_config.yaml so that rattler-build
evaluates the legacy `# [selector]` comments. `channel_sources`/`channel_targets`
are removed so that channels can be passed on the command line (the local
output directory is then used as an extra channel by rattler-build).

Usage: python prepare_pinning.py DEST_DIR [PINNING_REF]
"""
import sys
import urllib.request
from pathlib import Path

dest = Path(sys.argv[1])
ref = sys.argv[2] if len(sys.argv) > 2 else "main"
url = f"https://raw.githubusercontent.com/conda-forge/conda-forge-pinning-feedstock/{ref}/recipe/conda_build_config.yaml"
text = urllib.request.urlopen(url, timeout=60).read().decode()

out, skip = [], False
for line in text.splitlines():
    if line.startswith(("channel_sources:", "channel_targets:")):
        skip = True
        continue
    if skip and (line.startswith(" ") or line.startswith("-") or not line.strip()):
        continue
    skip = False
    out.append(line)

dest.mkdir(parents=True, exist_ok=True)
(dest / "conda_build_config.yaml").write_text("\n".join(out) + "\n")
print(f"wrote {dest / 'conda_build_config.yaml'} from {url}")
