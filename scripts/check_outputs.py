"""Sanity checks on the packages produced in an output directory.

- prints the file manifest of every package (also written to manifest.txt)
- fails if the same file is shipped by two *different* package names
  (that would clobber at install time, e.g. a vendored ggml in llama.cpp)

Usage: python check_outputs.py OUTPUT_DIR
"""
import io
import json
import sys
import tarfile
import zipfile
from collections import defaultdict
from pathlib import Path

import zstandard


def read_conda(path: Path):
    with zipfile.ZipFile(path) as z:
        info = next(n for n in z.namelist() if n.startswith("info-") and n.endswith(".tar.zst"))
        raw = zstandard.ZstdDecompressor().stream_reader(io.BytesIO(z.read(info)))
        with tarfile.open(fileobj=raw, mode="r|") as tar:
            data = {}
            for m in tar:
                if m.name in ("info/index.json", "info/paths.json"):
                    data[m.name] = json.load(tar.extractfile(m))
    idx = data["info/index.json"]
    files = [p["_path"] for p in data["info/paths.json"]["paths"]]
    return idx, files


def main(outdir: str) -> int:
    owners = defaultdict(set)
    lines = []
    for pkg in sorted(Path(outdir).rglob("*.conda")):
        idx, files = read_conda(pkg)
        lines.append(f"== {idx['name']} {idx['version']} {idx['build']} ({idx['subdir']}): {len(files)} files")
        lines += [f"   {f}" for f in files]
        for f in files:
            owners[f].add(idx["name"])
    Path(outdir, "manifest.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    clashes = {f: n for f, n in owners.items() if len(n) > 1}
    if clashes:
        print("\nERROR: files shipped by more than one package:")
        for f, n in sorted(clashes.items()):
            print(f"   {f}: {sorted(n)}")
        return 1
    print(f"\nOK: {len(owners)} distinct files, no file shipped by two packages")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
