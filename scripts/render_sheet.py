# render_<name>.png: the picked picture, then the 3D model from the front, three-quarter, side and back.
import sys
from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
L = Path(r"C:\Users\hggru\Game_dev\ai3d_out\faction_leaders"); name, title = sys.argv[1], sys.argv[2]
tf = ImageFont.truetype("arialbd.ttf", 46); lf = ImageFont.truetype("arialbd.ttf", 34); INK = (60, 40, 90); TOP = 80
cells = [("picture", L / name / "front.png")] + [(k, L / name / "render" / f"v_{k}.png") for k in ("front", "three", "side", "back")]
H = 520
ims = []
for lab, p in cells:
    im = Image.open(p).convert("RGB"); ims.append((lab, im.resize((round(im.width * H / im.height), H))))
W = sum(i.width for _, i in ims) + 10 * (len(ims) + 1)
c = Image.new("RGB", (W, TOP + H + 60), "white"); d = ImageDraw.Draw(c)
d.text((W // 2, TOP // 2), title, font=tf, fill=INK, anchor="mm"); x = 10
for lab, im in ims:
    c.paste(im, (x, TOP)); d.text((x + im.width // 2, TOP + H + 30), {"three": "3/4"}.get(lab, lab), font=lf, fill=INK, anchor="mm"); x += im.width + 10
c.save(L / name / f"render_{name}.png")
c.resize((1600, round(c.height * 1600 / c.width)), Image.LANCZOS).save(L / name / f"render_{name}.jpg", quality=85)
print("ok", c.size)
