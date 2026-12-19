"""The Lua mods' part of a release (shared by make_release.py, make_release_linux.py and
make_release_macos.py): every example mod, turned off (mods-examples/<mod>/: a player copies a
folder into scripts/), the scripts folder's README, editor stubs (types/) and the licenses. The
mods' standard libraries are built into the game (gtav/CMakeLists.txt), so nothing goes into
scripts/lib. Tests (*_test.lua) are left out."""
import shutil
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPTS = REPO / "tools" / "scripts"


def add_mods(out: Path, scripts_readme: Path, licenses: Path):
    """mods-examples/ and types/ into `out`, the README to `scripts_readme`, licenses into `licenses`."""
    examples = out / "mods-examples"
    for mod in sorted(p for p in (SCRIPTS / "examples").iterdir() if p.is_dir()):
        if not (mod / "main.lua").is_file():
            raise SystemExit(f"example mod without main.lua: {mod}")
        shutil.copytree(mod, examples / mod.name, ignore=shutil.ignore_patterns("*_test.lua"))
    shutil.copy2(SCRIPTS / "README.txt", examples / "README.txt")
    scripts_readme.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(SCRIPTS / "README.txt", scripts_readme)
    types = out / "types"
    types.mkdir(parents=True, exist_ok=True)
    for name in ("gtav_api.d.lua", "natives.d.lua"):  # never natives_sig.lua (made from unlicensed data)
        if (SCRIPTS / "types" / name).is_file():
            shutil.copy2(SCRIPTS / "types" / name, types / name)
    licenses.mkdir(parents=True, exist_ok=True)
    shutil.copy2(REPO / "thirdparty" / "lua" / "LICENSE", licenses / "Lua.txt")
    if (types / "natives.d.lua").is_file():
        shutil.copy2(SCRIPTS / "types" / "ScriptHookVDotNet-LICENSE.txt", licenses / "ScriptHookVDotNet.txt")
