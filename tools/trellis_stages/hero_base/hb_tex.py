# hero_base texture: the dark specks painted out of the tee and shorts, and the old big nose's light and shade
# repainted as plain skin (the colour of the face just round it).  python hb_tex.py <hero_base dir> <scratch dir>
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
T, S = sys.argv[1], sys.argv[2]
tris = np.load(S + r"\hb_uv.npy", allow_pickle=True)[0]
im = Image.open(T + r"\hero_boy_ai_tex.png").convert("RGB"); N = im.size[0]
a = np.asarray(im).astype(float); out = a.copy()


def mask(polys):
    mk = Image.new("L", im.size, 0); d = ImageDraw.Draw(mk)
    for t in polys:
        d.polygon([(u * N, (1 - v) * N) for u, v in t], fill=255)
    return mk


skin = np.asarray(mask(tris["Skin"])) > 0
blur = np.asarray(im.filter(ImageFilter.GaussianBlur(12))).astype(float)
for part in ("Top", "Shorts"):
    mk = (np.asarray(mask(tris[part])) > 0) & ~skin
    inner = np.asarray(Image.fromarray((mk * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(5))) > 0
    lum = a.mean(2); med = np.median(lum[mk]); colmed = np.median(a[mk], 0); sat = a.max(2) - a.min(2)
    bad = inner & ((lum < 0.8 * med) | (sat > 28))
    bad = (np.asarray(Image.fromarray((bad * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 0) & mk
    fill = np.where(((blur.mean(2) < 0.85 * med) | ((blur.max(2) - blur.min(2)) > 20))[..., None], colmed, blur)
    out[bad] = fill[bad]
    print("SPECKS", part, "painted", int(bad.sum()), "of", int(mk.sum()))
import json
_j = json.load(open(T + r"\nose_patch_uv.json"))
patch, ring = _j["patch"], _j["ring"]
pm = mask(patch); m = np.asarray(pm) > 0
rm = np.asarray(mask(ring)) > 0
col = np.median(a[rm], 0)
feather = np.asarray(pm.filter(ImageFilter.GaussianBlur(5))).astype(float)[..., None] / 255
grow = np.asarray(pm.filter(ImageFilter.MaxFilter(7))) > 0
# paint the nose area on the mesh, not in the texture (its UV islands are small and scattered): the colour at each
# point just outside it is read from the texture, spread smoothly over the points inside (relaxed along the edges),
# and each triangle is painted from its corners' colours with a 2 pixel margin, so no seam shows
polys, dnv = _j["polys"], {int(k): v for k, v in _j["dn"].items()}
R_IN = 0.07


def sample(u, v):
    x = min(N - 1, max(0, int(u * N))); y = min(N - 1, max(0, int((1 - v) * N)))
    return out[max(0, y - 1):y + 2, max(0, x - 1):x + 2].reshape(-1, 3).mean(0)


acc, cnt, nbr = {}, {}, {}
for vs, uvs in polys:
    for k, (vi, uv) in enumerate(zip(vs, uvs)):
        if dnv[vi] >= R_IN:
            acc[vi] = acc.get(vi, 0) + sample(*uv); cnt[vi] = cnt.get(vi, 0) + 1
        nbr.setdefault(vi, set()).update([vs[k - 1], vs[(k + 1) % len(vs)]])
colv = {vi: acc[vi] / cnt[vi] for vi in acc}
free = [vi for vi in dnv if dnv[vi] < R_IN]
for vi in free:
    colv[vi] = col.copy()
for _ in range(600):
    for vi in free:
        ns = [colv[n] for n in nbr[vi] if n in colv]
        colv[vi] = sum(ns) / len(ns)
painted = 0
for vs, uvs in polys:
    if min(dnv[v] for v in vs) >= R_IN:
        continue
    pts = np.array([(u * N, (1 - v) * N) for u, v in uvs]); cs = np.array([colv[v] for v in vs])
    for k in range(1, len(vs) - 1):
        tri = pts[[0, k, k + 1]]; tc = cs[[0, k, k + 1]]
        x0, y0 = np.floor(tri.min(0) - 2).astype(int); x1, y1 = np.ceil(tri.max(0) + 2).astype(int)
        X, Y = np.meshgrid(np.arange(max(0, x0), min(N, x1 + 1)) + 0.5, np.arange(max(0, y0), min(N, y1 + 1)) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = tri
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9:
            continue
        l1 = ((by - cy) * (X - cx) + (cx - bx) * (Y - cy)) / den
        l2 = ((cy - ay) * (X - cx) + (ax - cx) * (Y - cy)) / den
        l3 = 1 - l1 - l2
        tol = 2.0 / max(1.0, np.sqrt(abs(den)))
        ins = (l1 > -tol) & (l2 > -tol) & (l3 > -tol)
        L = np.clip(np.stack([l1, l2, l3], -1), 0, None); L /= np.maximum(L.sum(-1, keepdims=True), 1e-9)
        c = L @ tc
        yy = (Y[ins] - 0.5).astype(int); xx = (X[ins] - 0.5).astype(int)
        out[yy, xx] = c[ins]; painted += int(ins.sum())
print("NOSE mesh-painted", len(free), "points inside,", painted, "pixels")
print("NOSE repaint", int(m.sum()), "pixels with", col.round(), "from", int(rm.sum()), "ring pixels")
Image.fromarray(out.clip(0, 255).astype(np.uint8)).save(T + r"\hero_base_tex.png")
