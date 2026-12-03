# Contact sheets and a GIF from tools/capture_hero_limits.gd's shots (Dec 3 2026): every hero's full-height shot on
# one numbered sheet, every face on another, and the run-and-jump frames as one looping GIF.
#   python tools/hero_limits_sheets.py <capture folder>
# Writes sheet_full.png, sheet_faces.png and run_jump.gif into the same folder.
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

d = Path(sys.argv[1])


def font(size):
    try:
        return ImageFont.truetype("arialbd.ttf", size)
    except OSError:
        return ImageFont.load_default()


def sheet(prefix, cell, cols, out):
    shots = sorted(d.glob(prefix + "_*.png"))
    rows = (len(shots) + cols - 1) // cols
    img = Image.new("RGB", (cols * cell[0], rows * cell[1]), (240, 241, 246))
    draw = ImageDraw.Draw(img)
    f = font(int(cell[1] * 0.08))
    for i, p in enumerate(shots):
        x, y = (i % cols) * cell[0], (i // cols) * cell[1]
        img.paste(Image.open(p).convert("RGB").resize(cell, Image.LANCZOS), (x, y))
        draw.text((x + 8, y + 4), p.stem.split("_")[-1], fill=(30, 30, 60), font=f)
    img.save(d / out)
    print("SHEET", out, len(shots))


sheet("full", (200, 300), 7, "sheet_full.png")
sheet("face", (240, 240), 7, "sheet_faces.png")
frames = [Image.open(p).convert("RGB").resize((720, 420), Image.LANCZOS) for p in sorted((d / "run").glob("*.png"))]
if frames:
    pal = [f.quantize(colors=128, method=Image.Quantize.MEDIANCUT) for f in frames]
    pal[0].save(d / "run_jump.gif", save_all=True, append_images=pal[1:], duration=67, loop=0)
    print("GIF", len(frames), "frames")
