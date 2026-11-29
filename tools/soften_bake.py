"""Softens a baked detail texture that came out too strong, without baking it again.

The before/after check of every bake (28 Nov 2026) found a few bakes whose shadows or tint were too heavy: dark smudges
round characters' jaws, grimy grandstands, blotchy fur. Re-baking takes minutes to hours each and would move every
other texel too, so this pulls only the strength down, the same way for the whole texture.

    python tools/soften_bake.py <png> ao|tint|orm --keep K [--floor F]

    ao    a character's detail_ao.png (grey, every channel): value = max(F, 1 - K * (1 - value))
    tint  a character's detail_tint.png (the grey multiplier on its colours): value = 1 - K * (1 - value)
    orm   a prop's *_orm.png: only its red channel (occlusion), as for ao; roughness and metalness are kept
    color a prop's *_color.png: every colour pulled towards the texture's own average colour, so blotches and bands
          fade (value = mean + K * (value - mean)); black texels (the unused space) are left alone
    normal a *_normal.png: the bumps flattened to K of their height

K is how much of the darkening is kept (1 changes nothing, 0 takes it all away). F is the darkest it may be after.
The texture is written in place (git keeps the old one). Run it again on an already softened file and it softens
again, so each file is softened once: tools/softened_bakes.txt lists what was done and with what numbers.
"""
import sys

import numpy as np
from PIL import Image


def soften(path, kind, keep, floor):
    im = Image.open(path)
    mode = im.mode
    a = np.asarray(im.convert("RGBA")).astype(np.float32) / 255.0
    if kind == "color":
        used = a[..., :3].max(axis=2) > 0.02
        mean = a[..., :3][used].mean(axis=0)
        a[..., :3] = np.where(used[..., None], mean + keep * (a[..., :3] - mean), a[..., :3])
        chans = []
    elif kind == "normal":
        xy = (a[..., :2] * 2.0 - 1.0) * keep
        z = np.sqrt(np.clip(1.0 - (xy ** 2).sum(axis=2), 0.0, 1.0))
        a[..., 0] = xy[..., 0] * 0.5 + 0.5
        a[..., 1] = xy[..., 1] * 0.5 + 0.5
        a[..., 2] = z * 0.5 + 0.5
        chans = []
    else:
        chans = [0] if kind == "orm" else [0, 1, 2]
    for c in chans:
        v = 1.0 - keep * (1.0 - a[..., c])
        if kind != "tint":
            v = np.maximum(v, floor)
        a[..., c] = v
    out = Image.fromarray(np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA")
    out.convert(mode if mode in ("RGB", "RGBA", "L") else "RGBA").save(path)


def main(argv):
    if len(argv) < 3 or argv[2] not in ("ao", "tint", "orm", "color", "normal"):
        print(__doc__)
        return 1
    keep = float(argv[argv.index("--keep") + 1]) if "--keep" in argv else 0.5
    floor = float(argv[argv.index("--floor") + 1]) if "--floor" in argv else 0.0
    soften(argv[1], argv[2], keep, floor)
    print("softened", argv[1], argv[2], "keep", keep, "floor", floor)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
