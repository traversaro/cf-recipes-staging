"""Compare the web client built by the recipe with the one in the PyPI wheel.

Usage: python compare_with_wheel.py PACKAGE.conda flet_web-X.Y.Z-py3-none-any.whl
Needs zstandard.
"""

import hashlib
import io
import sys
import tarfile
import zipfile

import zstandard

ROOT = "flet_web/"

with zipfile.ZipFile(sys.argv[1]) as z:
    name = next(n for n in z.namelist() if n.startswith("pkg-"))
    raw = zstandard.ZstdDecompressor().stream_reader(io.BytesIO(z.read(name)))
    ours = {}
    with tarfile.open(fileobj=raw, mode="r|") as tar:
        for m in tar:
            if m.isfile() and m.name.startswith("site-packages/" + ROOT):
                ours[m.name.removeprefix("site-packages/")] = tar.extractfile(m).read()
with zipfile.ZipFile(sys.argv[2]) as z:
    theirs = {n: z.read(n) for n in z.namelist() if n.startswith(ROOT) and n[-1] != "/"}

same = [n for n in ours if theirs.get(n) == ours[n]]
diff = [n for n in ours if n in theirs and theirs[n] != ours[n]]
print(f"identical files:      {len(same)} ({sum(len(ours[n]) for n in same) / 1e6:.1f} MB)")
for n in sorted(same, key=lambda n: -len(ours[n]))[:12]:
    print(f"   = {len(ours[n]):>10}  {hashlib.sha256(ours[n]).hexdigest()[:16]}  {n}")
print(f"different files:      {len(diff)}")
for n in sorted(diff):
    print(f"   ! {len(ours[n]):>10} vs {len(theirs[n])}  {n}")
only_ours = sorted(set(ours) - set(theirs))
only_theirs = sorted(set(theirs) - set(ours))
print(f"only in this package: {only_ours}")
size = sum(len(theirs[n]) for n in only_theirs)
print(f"only in the wheel:    {len(only_theirs)} files ({size / 1e6:.1f} MB)")
for n in only_theirs:
    print(f"   - {len(theirs[n]):>10}  {n}")

unexpected = [n for n in only_theirs if not n.startswith(ROOT + "web/pyodide/")]
assert not unexpected, f"missing from the package: {unexpected}"
assert not only_ours, f"not shipped by upstream: {only_ours}"
