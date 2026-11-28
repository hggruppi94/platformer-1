# Line the side and back pictures up with the front one before the 3D build (Dash, Nov 28 2026). Qwen draws a side or
# back view in the framing of the pose picture it was given (Bruno's), not of the character's own front, so Dash was
# smaller in them than in his front. Pixal3D and project_views.py both take the pictures to be from cameras the same
# distance away, so the shape came out wrong and the light grey background was painted onto his sides and back.
# Each of side.png, side2.png and back.png is scaled so the character is as tall as in front.png, standing on the same
# line and centred on the same spot (the old one is kept as <name>_unaligned.png).
#   python align_views.py <views dir>
import sys
from pathlib import Path
import numpy as np
from PIL import Image

d = Path(sys.argv[1])


def box(im):
    """The character's box in a picture on a plain background: everything that differs from the corners' colour."""
    a = np.asarray(im.convert("RGB")).astype(int)
    h, w, _ = a.shape
    k = 12
    bg = np.median(np.concatenate([a[:k, :k].reshape(-1, 3), a[:k, -k:].reshape(-1, 3),
                                   a[-k:, :k].reshape(-1, 3), a[-k:, -k:].reshape(-1, 3)]), 0)
    fg = np.abs(a - bg).max(2) > 28
    rows = np.where(fg.sum(1) > w * 0.004)[0]
    cols = np.where(fg.sum(0) > h * 0.004)[0]
    return cols[0], rows[0], cols[-1], rows[-1], tuple(int(c) for c in bg)


fx0, fy0, fx1, fy1, _ = box(Image.open(d / "front.png"))
fh, fcx = fy1 - fy0, (fx0 + fx1) / 2
print("ALIGN front box", (fx0, fy0, fx1, fy1))
for name in ("side", "side2", "back"):
    p = d / f"{name}.png"
    if not p.exists():
        continue
    keep = d / f"{name}_unaligned.png"
    im = Image.open(keep if keep.exists() else p).convert("RGB")
    if not keep.exists():
        im.save(keep)
    x0, y0, x1, y1, bg = box(im)
    s = fh / max(1, y1 - y0)
    big = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
    out = Image.new("RGB", im.size, bg)
    # the character's middle and feet go where the front's are
    ox = round(fcx - (x0 + x1) / 2 * s)
    oy = round(fy1 - y1 * s)
    out.paste(big, (ox, oy))
    out.save(p)
    print("ALIGN", name, "scaled", round(s, 3), "moved", (ox, oy))
