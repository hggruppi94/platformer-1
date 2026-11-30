"""List every imported picture in the project and what it costs the graphics card.

Run from anywhere:  python tools/audit_textures.py [--top N] [--csv out.csv]

For each .png/.jpg with an .import file it reads the picture's size from the file header and the import settings
(compression mode, mipmaps, size limit), then works out roughly how much video memory it takes once loaded:
lossless and lossy pictures go to the card as plain RGBA (4 bytes a pixel), VRAM compressed ones as BC (1 byte a
pixel for BC7/BC3, half that for BC1), and mipmaps add a third. That's an estimate: it can't tell which pictures a
place really loads, only what each one costs if it does. The runtime numbers come from profile_loading.gd.
"""
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODES = {0: "lossless", 1: "lossy", 2: "vram", 3: "vram_uncompressed", 4: "basis"}


def png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    return struct.unpack(">II", head[16:24])


def jpg_size(path):
    with open(path, "rb") as f:
        data = f.read()
    i = 2
    while i < len(data) - 9:
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xC0, 0xC1, 0xC2):
            h, w = struct.unpack(">HH", data[i + 5:i + 9])
            return w, h
        i += 2 + struct.unpack(">H", data[i + 2:i + 4])[0]
    return None


def params(import_path):
    out = {}
    vram_seen = None
    with open(import_path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if '"vram_texture"' in line:
                vram_seen = "true" in line
            if "=" in line and not line.startswith("["):
                k, v = line.split("=", 1)
                out[k] = v
    out["_vram_seen"] = vram_seen
    return out


def estimate(w, h, mode, mipmaps, limit):
    if limit and max(w, h) > limit:
        s = limit / max(w, h)
        w, h = int(w * s), int(h * s)
    per_pixel = 1.0 if mode in (2, 4) else 4.0
    size = w * h * per_pixel
    if mipmaps:
        size *= 4.0 / 3.0
    return size


def main():
    top = 40
    csv_path = None
    args = sys.argv[1:]
    if "--top" in args:
        top = int(args[args.index("--top") + 1])
    if "--csv" in args:
        csv_path = args[args.index("--csv") + 1]
    rows = []
    for d, dirs, files in os.walk(ROOT):
        dirs[:] = [x for x in dirs if x not in (".godot", ".git", "build")]
        for name in files:
            if not name.lower().endswith((".png.import", ".jpg.import", ".jpeg.import")):
                continue
            imp = os.path.join(d, name)
            src = imp[:-len(".import")]
            if not os.path.exists(src):
                continue
            p = params(imp)
            if p.get("importer", '"texture"').strip('"') != "texture":
                continue
            size = png_size(src) if src.lower().endswith(".png") else jpg_size(src)
            if not size:
                continue
            mode = int(p.get("compress/mode", "0"))
            mips = p.get("mipmaps/generate", "false") == "true"
            limit = int(p.get("process/size_limit", "0"))
            # A texture Godot noticed in 3D gets VRAM compression when detect_3d says so; the "vram_texture" flag in
            # the .import file's metadata says whether that has happened.
            if p.get("_vram_seen"):
                mode = 2
            est = estimate(size[0], size[1], mode, mips, limit)
            rows.append((est, os.path.relpath(src, ROOT).replace("\\", "/"), size, MODES.get(mode, str(mode)), mips))
    rows.sort(reverse=True)
    total = sum(r[0] for r in rows)
    by_mode = {}
    for r in rows:
        by_mode.setdefault(r[3], [0, 0.0])
        by_mode[r[3]][0] += 1
        by_mode[r[3]][1] += r[0]
    print("%d pictures, about %.0f MB of video memory if every one were loaded" % (len(rows), total / 1048576))
    for m, (n, b) in sorted(by_mode.items(), key=lambda kv: -kv[1][1]):
        print("  %-18s %4d pictures  %7.0f MB" % (m, n, b / 1048576))
    big = [r for r in rows if max(r[2]) >= 2048]
    print("  %d pictures are 2048 px or more across (%.0f MB)" % (len(big), sum(r[0] for r in big) / 1048576))
    print("\nBiggest %d:" % top)
    for est, path, size, mode, mips in rows[:top]:
        print("  %7.1f MB  %5dx%-5d %-9s %s  %s" % (est / 1048576, size[0], size[1], mode, "mip" if mips else "   ", path))
    if csv_path:
        with open(csv_path, "w", encoding="utf-8") as f:
            f.write("mb,width,height,mode,mipmaps,path\n")
            for est, path, size, mode, mips in rows:
                f.write("%.2f,%d,%d,%s,%s,%s\n" % (est / 1048576, size[0], size[1], mode, mips, path))


if __name__ == "__main__":
    main()
