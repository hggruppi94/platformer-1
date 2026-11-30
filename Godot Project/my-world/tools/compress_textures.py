"""Makes every model texture squeeze down on the graphics card (30 Nov 2026, the video memory check).

The textures Godot pulled out of our .glb models were imported "Lossless": kept whole on the graphics card, 4 bytes a
pixel plus a third more for the smaller copies used far away (mipmaps). A 4096 character texture took 85 MB and a
2048 prop texture 21 MB, about 9.7 GB if every one was loaded. Games squeeze them with the card's own formats instead
(BC7 for colours, BC5 for normal maps, 1 byte a pixel), which the card reads directly and nearly can't be told apart.

This sets, in every .png.import under models/: compress/mode=2 (VRAM compressed), compress/high_quality=true (BC7 /
BC5 rather than the blockier DXT1/DXT5), mipmaps on, and normal maps (names with "normal") marked as normal maps.
UI pictures and sprite sheets outside models/ stay lossless (they're drawn flat, pixel for pixel).
Then run Godot's import once (godot --headless --path "Godot Project/my-world" --import) to make the new versions.
Run from the repo root: python3 "Godot Project/my-world/tools/compress_textures.py"
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SETS = {
    "compress/mode": "2",
    "compress/high_quality": "true",
    "mipmaps/generate": "true",
}


def fix(path: pathlib.Path) -> bool:
    text = path.read_text()
    new = text
    want = dict(SETS)
    want["compress/normal_map"] = "1" if "normal" in path.name.lower() else "0"
    for key, value in want.items():
        new = re.sub(rf"^{re.escape(key)}=.*$", f"{key}={value}", new, flags=re.M)
    if new != text:
        path.write_text(new)
        return True
    return False


def main() -> None:
    changed = 0
    files = sorted((ROOT / "models").rglob("*.png.import"))
    for f in files:
        changed += fix(f)
    print(f"{changed} of {len(files)} model textures set to VRAM compressed")


if __name__ == "__main__":
    sys.exit(main())
