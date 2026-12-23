"""Makes the release zip, one VISE package folder: python package.py <output folder of build.cmd> [folder for the zip]"""
import json
import re
import sys
import zipfile
from pathlib import Path

ID = "atm_mod"  # as the loose script of 1.0.0: VISE then leaves that one out and keeps its saved data

root = Path(__file__).resolve().parent
plugin = (Path(sys.argv[1]) / "plugins" / "atm-mod.asi").read_bytes()
version = re.search(r'"atm-mod", "([\d.]+)"', (root / "src/atm_mod.cpp").read_text()).group(1)
if version.encode() not in plugin:
    sys.exit(f"the plugin is not version {version}: build it again")
if f"## {version} " not in (root / "CHANGELOG.md").read_text():
    sys.exit(f"CHANGELOG.md has no {version}")

modules = sorted((root / "scripts/lib").glob("*.luau"))
names = {path.stem for path in modules}


def script(path: Path) -> bytes:
    """The script with the mod's own modules asked for from the package ("@/name")."""
    def own(match: re.Match) -> str:
        return f'require("@/{match[1]}")' if match[1] in names else match[0]
    return re.sub(r'require\("([^"]+)"\)', own, path.read_text(encoding="utf-8")).encode()


manifest = {
    "schema": "vise.mod.v1",
    "id": ID,
    "name": "Better ATMs",
    "version": version,
    "entry": "scripts/main.luau",
    "plugins": ["plugins/atm-mod.asi"],
}
files = {
    "vise.mod.json": (json.dumps(manifest, indent=2) + "\n").encode(),
    "plugins/atm-mod.asi": plugin,
    "scripts/main.luau": script(root / "scripts/atm_mod.luau"),
}
for path in modules:
    files[f"scripts/lib/{path.name}"] = script(path)
for name in ("README.md", "CHANGELOG.md", "LICENSE"):
    files[name] = (root / name).read_bytes()

folder = Path(sys.argv[2]) if len(sys.argv) > 2 else root / "dist"
folder.mkdir(exist_ok=True)
target = folder / f"Better-ATMs-{version}.zip"
with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as out:
    for name, data in files.items():
        out.writestr(f"packages/{ID}/{name}", data)
print(target)
