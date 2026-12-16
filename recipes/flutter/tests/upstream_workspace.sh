# Sourced by the test scripts: writable copy of the installed SDK in ./sdk, as a pub
# workspace reduced to the packages that the conda package ships.
export HOME="${PWD}/home" PUB_CACHE="${PWD}/pub-cache"
mkdir -p "${HOME}" sdk/share
cp -a "${PREFIX}/share/flutter" sdk/share/
chmod -R u+w sdk
for d in bin lib include; do ln -sfn "${PREFIX}/${d}" "sdk/${d}"; done
sdk="${PWD}/sdk/share/flutter"
flutter="${sdk}/bin/flutter"
dart="${sdk}/bin/dart"
"${PREFIX}/bin/python" - "${sdk}" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
p = root / "pubspec.yaml"
lines = []
for line in p.read_text().splitlines(keepends=True):
    m = re.match(r"  - (\S+)", line)
    if m is None or (root / m[1] / "pubspec.yaml").is_file():
        lines.append(line)
p.write_text("".join(lines))
PY
"${flutter}" config --no-analytics > /dev/null
(cd "${sdk}/packages/flutter" && "${flutter}" pub get)
