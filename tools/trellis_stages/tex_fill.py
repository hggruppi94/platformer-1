# Paints light, greyish smears inside a mask (face_mask.py) over with the colour round them, straight in a glb's
# colour texture (like tex_boost.py), keeping the light and shade: a smeared pixel takes the masked part's own median
# colour, scaled by how bright it was against the median brightness.
#   python tex_fill.py <in.glb> <out.glb> <mask.json from face_mask.py> [saturation below which a pixel counts, default 0.25]
#       [value above which it counts, default 0.6]
import io, json, struct, sys
import numpy as np
from PIL import Image

src, dst, maskp = sys.argv[1:4]
SAT = float(sys.argv[4]) if len(sys.argv) > 4 else 0.25
VAL = float(sys.argv[5]) if len(sys.argv) > 5 else 0.6
data = open(src, "rb").read()
jl = struct.unpack("<I", data[12:16])[0]
J = json.loads(data[20:20 + jl])
BIN = data[20 + jl + 8:]
base = {J["textures"][m["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]
        for m in J["materials"] if "baseColorTexture" in m.get("pbrMetallicRoughness", {})}
views = J["bufferViews"]
chunks = [BIN[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in views]
for i in base:
    bv = J["images"][i]["bufferView"]
    im = Image.open(io.BytesIO(chunks[bv])).convert("RGB")
    from PIL import ImageDraw
    mk = Image.new("L", im.size, 0); dr = ImageDraw.Draw(mk)
    for poly in json.load(open(maskp)):
        dr.polygon([(u * im.size[0], v * im.size[1]) for u, v in poly], fill=255)
    m = np.asarray(mk) > 127
    a = np.asarray(im).astype(np.float32) / 255
    mx, mn = a.max(2), a.min(2)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    smear = m & (sat < SAT) & (mx > VAL)
    good = m & ~smear & (sat >= SAT)
    if smear.sum() == 0 or good.sum() == 0:
        print("FILL nothing to do", smear.sum(), good.sum()); continue
    med = np.median(a[good], 0)
    k = mx[smear] / max(med.max(), 1e-6)
    a[smear] = np.clip(med[None, :] * np.clip(k, 0.6, 1.25)[:, None], 0, 1)
    out = Image.fromarray((a * 255 + .5).astype(np.uint8))
    b = io.BytesIO(); out.save(b, "PNG"); chunks[bv] = b.getvalue(); J["images"][i]["mimeType"] = "image/png"
    print("FILL", int(smear.sum()), "pixels with", [round(float(c), 3) for c in med])
nb = b""
for v, c in zip(views, chunks):
    while len(nb) % 4:
        nb += b"\0"
    v["byteOffset"] = len(nb); v["byteLength"] = len(c); nb += c
while len(nb) % 4:
    nb += b"\0"
J["buffers"][0]["byteLength"] = len(nb)
js = json.dumps(J, separators=(",", ":")).encode()
while len(js) % 4:
    js += b" "
with open(dst, "wb") as f:
    f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(nb)))
    f.write(struct.pack("<II", len(js), 0x4E4F534A)); f.write(js)
    f.write(struct.pack("<II", len(nb), 0x004E4942)); f.write(nb)
print("FILLED", dst)
