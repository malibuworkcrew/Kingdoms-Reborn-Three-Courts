"""Build the original Three Courts release using only the Python standard library."""
from hashlib import sha256
import json
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

from unreal import Pak, cook, fstring, pakfile, parse

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "src"
DIST = ROOT / "dist"
TITLE = "Kingdoms-Reborn-Three-Courts-1.0.0"
PAK = "PunCity-ThreeCourts_P.pak"
CONFIG = (
    "[Internationalization]\r\n"
    "-LocalizationPaths=%GAMEDIR%Content/Localization/Game\r\n"
    "+LocalizationPaths=%GAMEDIR%Content/Localization/ThreeCourts\r\n"
    "+LocalizationPaths=%GAMEDIR%Content/Localization/Game\r\n"
)


def build():
    if not __debug__:
        raise RuntimeError("Use Python without -O to enable file integrity checks.")
    data = json.loads((SRC / "strings.json").read_text(encoding="utf-8"))
    strings = {ns: {k: tuple(v) for k, v in group.items()} for ns, group in data.items()}
    loc = cook(strings)
    assert parse(loc) == strings
    prefix = "PunCity/Content/Localization/ThreeCourts/"
    files = {
        "PunCity/Config/Windows/WindowsGame.ini": CONFIG.encode("ascii"),
        prefix + "ThreeCourts.locmeta": (
            bytes.fromhex("4fee4ca1684855836c4c46bd70da507c00")
            + fstring("en") + fstring("en/ThreeCourts.locres")
        ),
        prefix + "en/ThreeCourts.locres": loc,
    }
    payload = pakfile(files)
    folder = DIST / TITLE
    folder.mkdir(parents=True, exist_ok=True)
    (folder / PAK).write_bytes(payload)
    pak = Pak(folder / PAK)
    try:
        assert pak.mount == "../../../" and set(pak.d) == set(files)
        for key, value in files.items():
            assert pak.read(key) == value
    finally:
        pak.f.close()

    bundle = {PAK: payload}
    for name in ("Install.cmd", "Remove.cmd", "Founding.cmd", "Founding.ps1",
                 "Manager.ps1", "Start-Here.html"):
        content = (SRC / name).read_bytes()
        if name == "Manager.ps1":
            assert content.count(b"@PAK_SHA256@") == 1
            content = content.replace(b"@PAK_SHA256@", sha256(payload).hexdigest().encode())
        (folder / name).write_bytes(content)
        bundle[name] = content

    # Preserve the original ZIP metadata so the unmodified source reproduces v1.0.0.
    zip_path = DIST / (TITLE + ".zip")
    times = {PAK: (2, 2, 32), "Start-Here.html": (2, 7, 44)}
    with ZipFile(zip_path, "w") as z:
        for name, content in sorted(bundle.items()):
            stamp = (2026, 12, 28) + times.get(name, (2, 8, 30))
            entry = ZipInfo(TITLE + "/" + name, stamp)
            entry.create_system = 0
            entry.external_attr = (0o100777 if name.endswith(".cmd") else 0o100666) << 16
            z.writestr(entry, content, compress_type=ZIP_DEFLATED, compresslevel=8)
    with ZipFile(zip_path) as z:
        assert z.testzip() is None and len(z.namelist()) == len(bundle)
        for name, content in bundle.items():
            assert z.read(TITLE + "/" + name) == content
    print(sum(map(len, strings.values())), "English overrides")
    print("PAK", sha256(payload).hexdigest())
    print("ZIP", sha256(zip_path.read_bytes()).hexdigest())
    return folder


if __name__ == "__main__":
    build()
