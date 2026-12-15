// Run Python code, and load the bundled micropip.
import { pathToFileURL } from "node:url";
import path from "node:path";
const dir = path.resolve(process.argv[2]);
const { loadPyodide, version } = await import(pathToFileURL(path.join(dir, "pyodide.mjs")));
const py = await loadPyodide({ indexURL: dir + path.sep });
console.log("pyodide", version, "python", py.runPython("import sys; sys.version"));

// extension modules with their own libraries, exceptions, threads of calls JS <-> Python
py.runPython(`
import bz2, ctypes, hashlib, json, lzma, sqlite3, zlib
from compression import zstd
data = b"pyodide" * 1000
for m in (bz2, lzma, zlib, zstd):
    assert m.decompress(m.compress(data)) == data
assert sqlite3.connect(":memory:").execute("select sum(x) from (select 1 as x union select 41)").fetchone() == (42,)
assert ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_int)(lambda x: x + 1)(1) == 2
try:
    1 / 0
except ZeroDivisionError as e:
    assert "division" in str(e)
def deep(n):
    return 0 if n == 0 else 1 + deep(n - 1)
assert deep(500) == 500
try:
    deep(10**6)
except RecursionError:
    pass
else:
    raise AssertionError("no RecursionError")
`);
const f = py.runPython("lambda x: [i * 2 for i in x]");
if (f([1, 2, 3]).toJs().join() !== "2,4,6") throw new Error("proxy");
const r = await py.runPythonAsync(`
import asyncio
await asyncio.sleep(0.01)
from js import Math
Math.max(1, 7)
`);
if (r !== 7) throw new Error("async");

// the two wheels of the package, whose hashes are in the lock file
await py.loadPackage(["micropip", "packaging"], { checkIntegrity: true });
py.runPython("import micropip, packaging; print('micropip', micropip.__version__)");

if (process.argv.includes("--network")) {
  // binary compatibility with the packages built by the Pyodide project
  const cdn = `https://cdn.jsdelivr.net/pyodide/v${version}/full/`;
  const names = ["numpy", "pandas", "pydantic-core", "cryptography"];
  const urls = [];
  const todo = [...names];
  const seen = new Set();
  while (todo.length) {
    const name = todo.pop();
    const p = py.lockfile.packages[name];
    if (!p) throw new Error(`${name} is not in the lock file`);
    if (seen.has(p.name)) continue;
    seen.add(p.name);
    if (p.name !== "micropip" && p.name !== "packaging") urls.push(cdn + path.basename(p.file_name));
    todo.push(...p.depends);
  }
  await py.loadPackage(urls);
  console.log(py.runPython(`
import numpy as np, pandas as pd, pydantic_core
from cryptography.fernet import Fernet
a = np.random.rand(50, 50)
assert np.allclose(np.linalg.inv(a) @ a, np.eye(50))
assert pd.DataFrame({"k": [1, 1, 2], "v": [1., 2., 3.]}).groupby("k").v.sum().tolist() == [3., 3.]
f = Fernet(Fernet.generate_key())
assert f.decrypt(f.encrypt(b"x")) == b"x"
"numpy " + np.__version__ + ", pandas " + pd.__version__
`));
}
console.log("ok");
