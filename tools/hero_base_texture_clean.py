# hero_base's painted texture, evened out (Dec 3 2026, the slider-limits check: tools/capture_hero_limits.gd). The AI
# painted every piece of the body its own shade, so on a light skin tone some shins came out orange-brown next to pale
# knees, and the tee and shorts had specks of skin and blue in them, which the game's tint (texture times colour over
# the painted colour: scripts/hero.gd _tint_paint) turned into odd patches.
#   python tools/hero_base_texture_clean.py <texture.png> <uv dump .npz from hero_base_limits.py> <out.png>
#
# For each material's part of the texture below the neck (the body's faces drawn by their UVs):
#   - specks that aren't its colour (grey on skin, skin or blue on the clothes) are filled from around them
#   - its broad shade is evened out to the colour the game expects there (SKIN_PAINT for skin, light grey for the
#     clothes), keeping the fine shading (folds, knuckles, creases)
# and the empty texture round every piece is filled from its nearest piece, so no other colour bleeds in at the edges.
import sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

tex, npz, out = sys.argv[1:4]
img = np.asarray(Image.open(tex).convert("RGB")).astype(np.float32) / 255.0
H, W = img.shape[:2]
d = np.load(npz)
names = list(d["names"])
WANT = {"Skin": np.array([172, 105, 72]) / 255.0, "Feet": np.array([172, 105, 72]) / 255.0,
        "Top": np.array([0.85, 0.85, 0.85]), "Shorts": np.array([0.85, 0.85, 0.85])}
BROAD = 80.0             # pixels: shading wider than this is evened out, finer shading is kept


NECK = 0.77              # the head is left as painted (evening it out showed the UV seams on the face); the neck and
                         # collar are cleaned with the rest


def mask_of(want, below=NECK):
    m = Image.new("L", (W, H), 0)
    dr = ImageDraw.Draw(m)
    for t, mi, z in zip(d["tris"], d["mats"], d["z"]):
        if names[mi] in want and z < below:
            dr.polygon([(u * W, (1 - v) * H) for u, v in t], fill=255)
    return np.asarray(m) > 0


def blur_in(a, m, s):
    # the average of a over the mask only, near each pixel
    w = ndimage.gaussian_filter(m.astype(np.float32), s)
    out = np.stack([ndimage.gaussian_filter(a[..., c] * m, s) for c in range(3)], -1)
    return out / np.maximum(w, 1e-4)[..., None]


res = img.copy()
owner = {g[0]: mask_of(g, 99.0) for g in (["Skin", "Feet"], ["Top"], ["Shorts"])}
done = np.zeros((H, W), bool)
for group in (["Skin", "Feet"], ["Top"], ["Shorts"]):
    # a few pixels past each piece's edge too: the AI painted a pale rim round most pieces, which showed as seams
    # (but never into another material's pieces: the skin has many tiny pieces packed between the clothes')
    others = np.zeros((H, W), bool)
    for k, om in owner.items():
        if k != group[0]:
            others |= om
    m = ndimage.binary_dilation(mask_of(group), iterations=4) & ~others
    want = WANT[group[0]]
    px = img.copy()
    mx = px.max(-1)
    mn = px.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    if group[0] in ("Skin", "Feet"):
        odd = m & ((sat < 0.2) | (px[..., 2] > px[..., 0]) | (mx < 0.1))   # grey, white, blue or black on the skin
    else:
        odd = m & ((sat > 0.12) | (mx < 0.1))                          # any colour, or black, on the light grey cloth
    good = m & ~odd
    fill = blur_in(px, good, 6.0)
    # (where no good pixel is near, as on the few faces that sat on the texture's empty black, the colour it wants)
    near = ndimage.gaussian_filter(good.astype(np.float32), 6.0) > 0.02
    fill[~near] = want
    px[odd] = fill[odd]
    broad = blur_in(px, m, BROAD)
    px = np.clip(px * (want / np.maximum(broad, 1e-3)), 0, 1)
    res[m] = px[m]
    done |= m
    print(group[0], "pixels", int(m.sum()), "specks filled", int(odd.sum()))
# the empty texture round each piece takes its nearest piece's colour (the head's pieces kept as they are)
covered = mask_of(names, 99.0) | done
_d, (iy, ix) = ndimage.distance_transform_edt(~covered, return_indices=True)
res = res[iy, ix]
Image.fromarray((res * 255 + 0.5).astype(np.uint8)).save(out)
print("SAVED", out)
