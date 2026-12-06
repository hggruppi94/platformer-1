"""Switch the 3D models' pictures to VRAM compression (30 Nov 2026).

Every picture under models/ had been imported "Lossless": stored small on disk but sent to the graphics card as plain
RGBA, 4 bytes a pixel. A 4096 x 4096 character texture took 85 MB of video memory with its mipmaps, and the Void
alone held 7 to 9 GB. Godot's "Detect 3D" only switches a picture to VRAM compression when the editor sees it used in
3D, and these were made by the bake scripts and imported headless, so it never happened.

This sets compress/mode to VRAM Compressed (BC on desktop: 4 to 8 times smaller on the card) for every .png/.jpg/.webp
under models/, and keeps mipmaps on:
  - normal maps (*normal*): high quality (BC7) and never squeezed into two channels, because our own shaders read
    .rgb from them (scenes/town/trees.gd, foliage.gd) and Godot's two-channel normal map format would lose blue
  - characters (models/characters): high quality (BC7, 1 byte a pixel), since they're seen close up in cutscenes
  - every other prop and surface: standard quality (BC1, or BC3 with alpha: 0.5 to 1 byte a pixel)
Pictures outside models/ (the HUD, the map, the pixel-art effects in scenes/fx) are 2D and stay as they are.

Run:  python tools/compress_textures.py [--dry-run]
Then re-import:  godot --headless --path "Godot Project/my-world" --import
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "models")


def wanted(path):
    rel = os.path.relpath(path, ROOT).replace("\\", "/").lower()
    name = os.path.basename(rel)
    want = {"compress/mode": "2", "mipmaps/generate": "true"}
    if "normal" in name:
        want["compress/high_quality"] = "true"
        want["compress/normal_map"] = "2"
    elif rel.startswith("models/characters/"):
        want["compress/high_quality"] = "true"
    else:
        want["compress/high_quality"] = "false"
    return want


def main():
    dry = "--dry-run" in sys.argv
    changed = 0
    seen = 0
    for d, _dirs, files in os.walk(MODELS):
        for name in files:
            if not name.lower().endswith((".png.import", ".jpg.import", ".jpeg.import", ".webp.import")):
                continue
            path = os.path.join(d, name)
            with open(path, encoding="utf-8", newline="") as f:
                text = f.read()
            if 'importer="texture"' not in text:
                continue
            seen += 1
            new = text
            for key, value in wanted(path[:-len(".import")]).items():
                pattern = re.compile(r"^%s=.*$" % re.escape(key), re.M)
                if pattern.search(new):
                    new = pattern.sub("%s=%s" % (key, value), new)
                else:
                    new = new.rstrip("\n") + "\n%s=%s\n" % (key, value)
            if new != text:
                changed += 1
                if not dry:
                    with open(path, "w", encoding="utf-8", newline="") as f:
                        f.write(new)
    print("%d pictures under models/, %d %s" % (seen, changed, "would change" if dry else "changed"))


if __name__ == "__main__":
    main()
