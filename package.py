"""Makes the release zip: python package.py <output folder of build.cmd>"""
import re
import sys
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parent
plugin = Path(sys.argv[1]) / "plugins" / "atm-mod.asi"
version = re.search(r'"atm-mod", "([\d.]+)"', (root / "src/atm_mod.cpp").read_text()).group(1)
if version.encode() not in plugin.read_bytes():
    sys.exit(f"{plugin} is not version {version}: build it again")
if f"## {version} " not in (root / "CHANGELOG.md").read_text():
    sys.exit(f"CHANGELOG.md has no {version}")

files = {"plugins/atm-mod.asi": plugin}
for path in sorted((root / "scripts").rglob("*.luau")):
    files[path.relative_to(root).as_posix()] = path
# In a folder of their own: runners have a README and LICENSE too.
for name in ("README.md", "CHANGELOG.md", "LICENSE"):
    files[f"Better ATMs/{name}"] = root / name

(root / "dist").mkdir(exist_ok=True)
target = root / "dist" / f"Better-ATMs-{version}.zip"
with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as out:
    for name, path in files.items():
        out.write(path, name)
print(target)
