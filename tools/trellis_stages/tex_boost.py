# Pixal3D's own colours come out pale and washed (the Gloop King's gold drapes read as cream), so a model's colour
# texture can be given back some saturation and contrast without baking again. Works straight on the glb: every
# picture used as a base colour gets the same lift, and the glb is written back.
#   python tex_boost.py <in.glb> <out.glb> [saturation, default 1.35] [contrast, default 1.1] [gamma, default 1.0]
import io, json, struct, sys
import numpy as np
from PIL import Image, ImageEnhance

src, dst = sys.argv[1], sys.argv[2]
SAT = float(sys.argv[3]) if len(sys.argv) > 3 else 1.35
CON = float(sys.argv[4]) if len(sys.argv) > 4 else 1.1
GAM = float(sys.argv[5]) if len(sys.argv) > 5 else 1.0
data = open(src, "rb").read()
jl = struct.unpack("<I", data[12:16])[0]
J = json.loads(data[20:20 + jl])
BIN = data[20 + jl + 8:]
base = {J["textures"][m["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]
        for m in J["materials"] if "baseColorTexture" in m.get("pbrMetallicRoughness", {})}
views = J["bufferViews"]
chunks = []
for v in views:
    o = v.get("byteOffset", 0)
    chunks.append(BIN[o:o + v["byteLength"]])
for i in base:
    bv = J["images"][i]["bufferView"]
    im = Image.open(io.BytesIO(chunks[bv])).convert("RGB")
    im = ImageEnhance.Contrast(ImageEnhance.Color(im).enhance(SAT)).enhance(CON)
    if GAM != 1.0:
        a = np.asarray(im).astype(np.float32) / 255.0
        im = Image.fromarray((np.power(a, GAM) * 255 + .5).astype(np.uint8))
    b = io.BytesIO(); im.save(b, "PNG"); chunks[bv] = b.getvalue()
    J["images"][i]["mimeType"] = "image/png"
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
print("BOOSTED", dst, len(base), "picture(s)")
