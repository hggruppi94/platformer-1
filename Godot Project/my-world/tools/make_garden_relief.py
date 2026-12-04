"""
Builds terrain/secret_garden_relief.json: the real hillside of Greystone, the Doheny estate in Beverly Hills (the
garden Hayden based the Secret Garden on), as the slope the whole garden sits on (scripts/secret_garden_land.gd base()).

    python tools/make_garden_relief.py                 (downloads the elevation tiles, keeps them in tools/.dem_cache)
    python tools/make_garden_relief.py --cached DIR    (uses tiles already saved in DIR)

Elevation: AWS Terrain Tiles (USGS 3D Elevation Program in the US, public domain), read the same way as
tools/make_earth_relief.py does for Earth. Greystone sits on a hillside that climbs to the north-northwest; the
garden climbs from its ivy door (z 0) to the Old House at the top (+z), so the real land is turned to match and the
Old House lands where Greystone Mansion is.

How the real slope is laid in:
  - Inside the walls it is squeezed (SQUEEZE) so it climbs the same ~22 m from the lakes to the top that the garden's
    terraces, stairs and pads were built for; the real swells and hollows across it stay. The bottom, round the
    lakes, is held level (as before), and every pad, lake, stair and path in secret_garden_land.gd still sits on it
    exactly as it did: they are drawn on top of this base.
  - Past the walls (the hills you see over them) the real land runs on at its real height above the wall's line,
    always rising a little, so you never look down past a wall.

What comes out: {"base": grid} with grid {x0, z0, step, w, d, data}, data base64 of little-endian uint16,
height = value / 100 - 200.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_earth_relief as er  # noqa: E402  (the tile reader, sampler and packer are shared)

OUT = os.path.join(os.path.dirname(HERE), "terrain", "secret_garden_relief.json")
MANSION = (34.0919, -118.4017)          # Greystone Mansion (34°5′31″N 118°24′6″W)
UPHILL = math.radians(-25.0)            # the real hill climbs this way (bearing from north) round the mansion
HOUSE_Z = 305.0                         # where the Old House stands in the garden
X_HALF, Z_MAX = 138.0, 322.0            # the garden's walls (keep in step with secret_garden_land.gd)
GRID_X, GRID_Z, STEP = (-176, 176), (-40, 360), 2
TOP = 22.0                              # how high the slope climbs inside the walls, door to house
FLAT_TO = (70.0, 140.0)                 # held level below the first, fully real past the second (the lakes' end)
OUT_RISE = 0.3                          # past the walls it rises at least this much a metre

# Areas built after a garden whose real ground has a shape of its own get that ground too, shrunk to fit: the real
# land round the real place, scaled down (both ways alike, so its slopes stay as steep as they really are), turned,
# and added on top of Greystone's hill inside a soft circle. Only ground above the real water or floor counts, so it
# only ever raises banks; the lakes, pads and paths in secret_garden_land.gd are still drawn on top.
#   name, real centre (lat, lon), game centre (x, z), turn (degrees), scale, radius (game m), fade (game m)
CLEAR = (1.0, 7.0)                      # real ground starts this far from a path, pad or shore, fully by the second
MAX_BANK = 0.4                          # added banks climb at most this much a metre (22 degrees)
PATCHES = [
    # Stourhead's lake (Wiltshire): the valley it fills, rising ~20 m within 200 m of its middle. Long way north-south
    # there, east-west here (Temple Lake), so turned a quarter. Its west bank stops short of the Lily Pond.
    ("Temple Lake: Stourhead", (51.10473, -2.32622), (4.0, 56.0), 90.0, 0.25, 80.0, 20.0),
]
# (Stowe's Palladian Bridge valley and Butchart's quarry were tried too, 3 Dec 2026: the free data there is too coarse,
# about 30 m a point, to show either; see docs/log.)


LAND_GD = os.path.join(os.path.dirname(HERE), "scripts", "secret_garden_land.gd")
KEEP_CLEAR = [((-22.0, 84.0), 9.0)]     # the Lake Temple (secret_garden_waters.gd TEMPLE), seated on level ground


def layout():
    """The gravel paths, level pads and lakes, read straight from secret_garden_land.gd so there's one list of them."""
    import re
    src = open(LAND_GD).read()

    def block(name):
        start = src.index(f"const {name} := [")
        depth, i = 0, src.index("[", start)
        for k in range(i, len(src)):
            depth += {"[": 1, "]": -1}.get(src[k], 0)
            if depth == 0:
                return re.sub(r"#[^\n]*", "", src[i:k + 1])
    vec = r"Vector2\(\s*(-?[\d.]+),\s*(-?[\d.]+)\)"
    paths = []
    for m in re.finditer(r"\[\[(.*?)\],\s*([\d.]+)\]", block("PATHS"), re.S):
        paths.append(([tuple(map(float, v)) for v in re.findall(vec, m.group(1))], float(m.group(2))))
    pads = [tuple(float(v) for v in m.groups()) for m in
            re.finditer(r'\["[^"]+",\s*(-?[\d.]+),\s*(-?[\d.]+),\s*(-?[\d.]+),\s*(-?[\d.]+),[^,]+,[^,]+,\s*([\d.]+)\]',
                        block("PADS"))]
    lakes = [tuple(float(v) for v in m.groups()) for m in re.finditer(vec + r",\s*" + vec, block("LAKES"))]
    return paths, pads, lakes


def clear_dist(X, Z):
    """How far each spot is from anything that must stay as built: a path, a pad, a lake's shore, the temple."""
    paths, pads, lakes = layout()
    d = np.full(X.shape, np.inf)
    for pts, half in paths:
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            vx, vz = bx - ax, bz - az
            t = np.clip(((X - ax) * vx + (Z - az) * vz) / max(vx * vx + vz * vz, 1e-3), 0, 1)
            d = np.minimum(d, np.hypot(X - ax - t * vx, Z - az - t * vz) - half)
    for x0, x1, z0, z1, blend in pads:
        inside_by = np.minimum(np.minimum(X - x0, x1 - X), np.minimum(Z - z0, z1 - Z))
        d = np.minimum(d, -inside_by - blend)
    for cx, cz, rx, rz in lakes:
        lr = np.hypot((X - cx) / rx, (Z - cz) / rz)
        d = np.minimum(d, (lr - 1.3) * min(rx, rz))       # (the shore runs out to 1.25 of the lake's size)
    for (cx, cz), r in KEEP_CLEAR:
        d = np.minimum(d, np.hypot(X - cx, Z - cz) - r)
    return d


def main():
    cache = os.path.join(HERE, ".dem_cache")
    if "--cached" in sys.argv:
        cache = sys.argv[sys.argv.index("--cached") + 1]
    dem = er.Dem(15, cache)
    # Game (x, z) -> metres east/south of the mansion: +z goes uphill, the house's spot is the mansion
    er.LAT0, er.LON0 = MANSION
    up = (math.sin(UPHILL), -math.cos(UPHILL))           # uphill as (east, south)
    right = (-up[1], up[0])                              # game +x, keeping the same handedness as the town's maps
    er.ROT = 0.0

    def real(x, z):
        e = right[0] * x + up[0] * (z - HOUSE_Z)
        s = right[1] * x + up[1] * (z - HOUSE_Z)
        return dem.at(*er.game_to_px(dem, e, s))

    xs = np.arange(GRID_X[0], GRID_X[1] + 1, STEP)
    zs = np.arange(GRID_Z[0], GRID_Z[1] + 1, STEP)
    raw = np.array([[real(x, z) for x in xs] for z in zs])
    raw = er.blur(raw, 4.0)                              # (8 m: smooths out the leftover houses and kerbs)
    X, Z = np.meshgrid(xs, zs)
    inside = (np.abs(X) <= X_HALF) & (Z >= 0) & (Z <= Z_MAX)
    r0 = raw[(np.abs(X) < 30) & (Z > 60) & (Z < 90)].mean()
    r1 = raw[(np.abs(X) < 30) & (Z > HOUSE_Z - 15) & (Z < HOUSE_Z + 15)].mean()
    squeeze = TOP / (r1 - r0)
    print(f"real hill: {r0:.1f} m by the lakes, {r1:.1f} m at the house ({r1 - r0:.1f} m); squeezed x{squeeze:.2f}")
    h = (raw - r0) * squeeze
    h = np.maximum(h * er.smoothstep(FLAT_TO[0], FLAT_TO[1], Z), 0.0)
    # Past the walls: the wall line's height, then the real land above it, never dipping
    cx = np.clip(X, -X_HALF, X_HALF)
    cz = np.clip(Z, 0, Z_MAX)
    edge_i = np.clip(np.round((cx - GRID_X[0]) / STEP).astype(int), 0, len(xs) - 1)
    edge_j = np.clip(np.round((cz - GRID_Z[0]) / STEP).astype(int), 0, len(zs) - 1)
    out = np.maximum(np.maximum(np.abs(X) - X_HALF, Z - Z_MAX), -Z)
    beyond = h[edge_j, edge_i] + np.maximum(raw - raw[edge_j, edge_i], 0.0) + out * OUT_RISE
    h = np.where(inside, h, beyond)
    clear = clear_dist(X, Z)
    for (name, (lat, lon), (gx0, gz0), turn, scale, radius, fade) in PATCHES:
        er.LAT0, er.LON0, er.ROT = lat, lon, 0.0
        t = math.radians(turn)
        dx, dz = (X - gx0) / scale, (Z - gz0) / scale            # real metres from the real centre, before turning
        rx, rz = dx * math.cos(t) - dz * math.sin(t), dx * math.sin(t) + dz * math.cos(t)
        near = np.hypot(X - gx0, Z - gz0) < radius + 1
        patch = np.zeros_like(h)
        floor = dem.at(*er.game_to_px(dem, 0.0, 0.0))
        for j, i in zip(*np.nonzero(near)):
            patch[j, i] = max(dem.at(*er.game_to_px(dem, rx[j, i], rz[j, i])) - floor, 0.0) * scale
        patch = er.blur(patch, 1.5)
        add = patch * er.smoothstep(radius, radius - fade, np.hypot(X - gx0, Z - gz0)) * inside
        add *= er.smoothstep(CLEAR[0], CLEAR[1], clear)      # paths, pads, shores and the temple stay as built
        # No bank steeper than MAX_BANK, so you can always walk up out of the water: lower any spot that stands too
        # far over a neighbour (the real lake edge, in this coarse data, is a step, and the fade at the circle's edge
        # squeezes the banks). Done on what is added, after the fade, so the fade can't make it steep again.
        lim = MAX_BANK * STEP
        for _ in range(200):
            before = add.copy()
            add[1:, :] = np.minimum(add[1:, :], add[:-1, :] + lim)
            add[:-1, :] = np.minimum(add[:-1, :], add[1:, :] + lim)
            add[:, 1:] = np.minimum(add[:, 1:], add[:, :-1] + lim)
            add[:, :-1] = np.minimum(add[:, :-1], add[:, 1:] + lim)
            if np.array_equal(before, add):
                break
        h = h + add
        print(f"{name}: banks up to {add.max():.1f} m (real floor {floor:.1f} m)")
    gy, gx = np.gradient(h, STEP)
    steep = np.degrees(np.arctan(np.hypot(gx, gy)))
    print(f"inside: {h[inside].min():.1f}..{h[inside].max():.1f} m, steepest {steep[inside].max():.0f} degrees; "
          f"past the walls up to {h.max():.0f} m")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    json.dump({"source": "USGS 3DEP via AWS Terrain Tiles; Greystone, Beverly Hills", "lat": MANSION[0],
               "lon": MANSION[1], "squeeze": round(squeeze, 3),
               "base": er.pack(h, GRID_X[0], GRID_Z[0], STEP)}, open(OUT, "w"))
    print(f"wrote {OUT} ({os.path.getsize(OUT) // 1024} KB)")


if __name__ == "__main__":
    main()
