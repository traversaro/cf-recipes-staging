"""package_config.py DART_SOURCE_DIR

Write the .dart_tool/package_config.json files of the Dart SDK and of the engine, that
`gclient sync` and `dart pub get` would make: the packages are those in the source tree.
"""

import json
import os
import re
import sys

dart = os.path.abspath(sys.argv[1])
engine = os.path.abspath(os.path.join(dart, "..", ".."))
DART = ["pkg", "third_party/pkg/core/pkgs", "third_party/pkg/tools/pkgs", "third_party/pkg/test/pkgs",
        "third_party/pkg/protobuf", "third_party/pkg/native/pkgs", "third_party/pkg"]
# only for the tests of the engine
ENGINE = ["testing", "testing/pkgs", "tools/pkg", "sky/packages"]


def find(root, dirs):
    found = {}
    for parent in dirs:
        parent = os.path.join(root, parent)
        for name in sorted(os.listdir(parent)) if os.path.isdir(parent) else []:
            pubspec = os.path.join(parent, name, "pubspec.yaml")
            if os.path.isfile(pubspec):
                with open(pubspec, encoding="utf8") as f:
                    text = f.read()
                sdk = re.search(r"^\s+sdk:\s*['\"]?[\^>=]*\s*(\d+\.\d+)", text, re.M)
                package = re.search(r"^name:\s*(\S+)", text, re.M)[1]
                found.setdefault(package, (os.path.join(parent, name), sdk[1] if sdk else "3.10"))
    return found


def write(root, packages):
    tool = os.path.join(root, ".dart_tool")
    os.makedirs(tool, exist_ok=True)
    entries = [
        {"name": name, "rootUri": os.path.relpath(path, tool), "packageUri": "lib/", "languageVersion": version}
        for name, (path, version) in packages.items()
    ]
    with open(os.path.join(tool, "package_config.json"), "w", encoding="utf8") as f:
        json.dump({"configVersion": 2, "packages": entries}, f, indent=1)
    print(root, len(entries), "Dart packages")


packages = find(dart, DART)
write(dart, packages)
write(engine, {**find(engine, ENGINE), **packages})
