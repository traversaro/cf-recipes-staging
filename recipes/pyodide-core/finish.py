"""finish.py STDLIB_ZIP LOCK_FILE DEST

* Byte-compile the zipped standard library, like upstream's releases
  (`pyodide py-compile`): Pyodide cannot write __pycache__ in it.
* Install the lock file, with the hashes of the wheels built by this recipe.
"""

import hashlib
import json
import pathlib
import py_compile
import sys
import tempfile
import zipfile

stdlib, lock, dest = map(pathlib.Path, sys.argv[1:])
DATE = (1980, 1, 1, 0, 0, 0)

with (
    zipfile.ZipFile(stdlib) as src,
    zipfile.ZipFile(dest / "python_stdlib.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=9) as out,
    tempfile.TemporaryDirectory() as tmp,
):
    for info in sorted(src.infolist(), key=lambda i: i.filename):
        name, data = info.filename, src.read(info)
        if name.endswith(".py"):
            py, pyc = pathlib.Path(tmp, "m.py"), pathlib.Path(tmp, "m.pyc")
            py.write_bytes(data)
            py_compile.compile(
                str(py),
                cfile=str(pyc),
                dfile=name,
                doraise=True,
                invalidation_mode=py_compile.PycInvalidationMode.UNCHECKED_HASH,
            )
            name, data = name + "c", pyc.read_bytes()
        entry = zipfile.ZipInfo(name, DATE)
        entry.compress_type = zipfile.ZIP_DEFLATED
        entry.external_attr = info.external_attr
        out.writestr(entry, data)

data = json.loads(lock.read_text())
for name in ("micropip", "packaging"):
    (wheel,) = dest.glob(f"{name}-*.whl")
    package = data["packages"][name]
    assert wheel.name == package["file_name"], (wheel.name, package["file_name"])
    package["sha256"] = hashlib.sha256(wheel.read_bytes()).hexdigest()
(dest / "pyodide-lock.json").write_text(json.dumps(data, separators=(",", ":")))
