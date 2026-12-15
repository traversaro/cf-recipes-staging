"""Write dart/.dart_tool/package_config.json for the packages the engine build compiles."""
import json, os, re, sys
root = sys.argv[1]
pk = {}
for base in ("pkg", "third_party/pkg/core/pkgs", "third_party/pkg/tools/pkgs", "third_party/pkg/test/pkgs", "third_party/pkg"):
    b = os.path.join(root, base)
    for n in sorted(os.listdir(b)) if os.path.isdir(b) else []:
        y = os.path.join(b, n, "pubspec.yaml")
        if os.path.isfile(y):
            t = open(y, encoding="utf8").read()
            name = re.search(r"^name:\s*(\S+)", t, re.M).group(1)
            sdk = re.search(r"^\s+sdk:\s*['\"]?[\^>=]*\s*(\d+\.\d+)", t, re.M)
            pk.setdefault(name, {"name": name, "rootUri": f"../{base}/{n}", "packageUri": "lib/", "languageVersion": sdk.group(1) if sdk else "3.10"})
os.makedirs(os.path.join(root, ".dart_tool"), exist_ok=True)
def entry(p, rel):
    return {**p, "rootUri": rel + p["rootUri"].removeprefix("..")}
json.dump({"configVersion": 2, "packages": list(pk.values())}, open(os.path.join(root, ".dart_tool/package_config.json"), "w"), indent=1)
# the engine's own workspace (const_finder, ...): same packages, seen from flutter/.dart_tool
eng = os.path.join(root, "..", "..")
os.makedirs(os.path.join(eng, ".dart_tool"), exist_ok=True)
json.dump({"configVersion": 2, "packages": [entry(p, "../third_party/dart") for p in pk.values()]}, open(os.path.join(eng, ".dart_tool/package_config.json"), "w"), indent=1)
print(len(pk), "Dart packages")
