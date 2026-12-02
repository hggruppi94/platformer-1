# Does a repainted drawing still line up with the drawing it was made from? (Dec 2 2026, texture_remake.py: Qwen
# sometimes turns the object or draws it again from another side, and then project_views.py would paint its colours
# onto the wrong parts.) The object's outline in each (everything not the plain backdrop) is compared; a repaint whose
# outline overlaps the drawing's by less than LIMIT is replaced by the drawing itself, so those parts keep their old
# paint.
#   python view_check.py <dir> [limit 0.85]
import sys, shutil
import numpy as np
from PIL import Image

d = sys.argv[1]
LIMIT = float(sys.argv[2]) if len(sys.argv) > 2 else 0.85


def mask(path):
    a = np.asarray(Image.open(path).convert("RGB").resize((256, 256)), np.float32) / 255
    k = 8
    bg = np.median(np.concatenate([a[:k, :k].reshape(-1, 3), a[:k, -k:].reshape(-1, 3), a[-k:, :k].reshape(-1, 3),
                                   a[-k:, -k:].reshape(-1, 3)]), 0)
    return np.abs(a - bg).max(2) > 0.12


for v in ["front", "side", "side2", "back"]:
    r, p = mask(f"{d}/render_{v}.png"), mask(f"{d}/{v}.png")
    iou = (r & p).sum() / max((r | p).sum(), 1)
    keep = iou >= LIMIT
    if not keep:
        shutil.copy(f"{d}/{v}.png", f"{d}/{v}_rejected.png")
        shutil.copy(f"{d}/render_{v}.png", f"{d}/{v}.png")
    print("VIEW", d.split("\\")[-1], v, round(float(iou), 3), "kept" if keep else "replaced by the drawing")
