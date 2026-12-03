"""
Builds terrain/earth_relief.json: the real shape of the land round Washington Depot, Connecticut (the town Stars
Hollow was based on), for Earth's ground (scripts/earth_land.gd).

    python tools/make_earth_relief.py                  (downloads the elevation tiles, keeps them in tools/.dem_cache)
    python tools/make_earth_relief.py --cached DIR     (uses tiles already saved in DIR)

Elevation: Mapzen / AWS "Terrain Tiles" (terrarium PNGs, https://registry.opendata.aws/terrain-tiles/), which in
the US come from the USGS 3D Elevation Program (public domain). No key needed. BlenderGIS (domlysz/BlenderGIS)
was the idea behind this: it pulls the same kind of real height data into Blender; we only need the numbers, so
this script reads them straight from the tiles and Godot never needs Blender.

How the real land is laid on the town (+X east, +Z south, a metre a unit, real size: nothing is stretched):
  - Whisper Creek is Bee Brook: the brook that runs down the west side of Washington Depot to the Shepaug River.
    The town's middle (the green) lands where the village is, east of the brook, so the brook's valley runs under
    the creek's line and the ridge between the brook and the Shepaug rises behind the east side of town.
  - Heights are in metres above the brook (its bed, where it passes the town, is 0).
  - Inside the town's walls (EarthLand X0..X1, Z0..Z1) the ground is "town": the real shape, smoothed so a board
    rolls over it, never below the brook (so no new water appears), squeezed to at most TOWN_MAX high, and flat
    (0) wherever something is built: every building, street, yard, fence and lamp, with a gentle run-out round
    each. What is built comes from tools/earth_built.json (written by tools/dump_earth_built.gd from the built town).
    So nothing has to move: the town stands on the valley floor, and the real hills rise in the open ground.
  - Past the walls the real land runs at full height: "near" (a 4 m grid out to NEAR from the town's middle) and
    "far" (a 40 m grid out to FAR) for the distant hills.

What comes out: {"town": grid, "near": grid, "far": grid}, each grid {x0, z0, step, w, d, data} where data is
base64 of little-endian uint16, height = value / 100 - 200 (centimetres, 200 m below the brook to 455 m above).
"""
import base64
import io
import json
import math
import os
import sys
import urllib.request

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
OUT = os.path.join(PROJECT, "terrain", "earth_relief.json")
BUILT = os.path.join(HERE, "earth_built.json")
URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"

# The town's middle in the real world: just east of Bee Brook in Washington Depot (41.6606 N, 73.3190 W is the
# village; the green goes ~90 m east of the brook, where the creek's line is in the town). The real brook runs a
# little east of south, the town's creek straight south, so the real land is turned by ROT to line them up.
LAT0, LON0 = 41.66060, -73.31841
ROT = math.radians(17.5)
X0, X1, Z0, Z1 = -160, 100, -160, 110          # EarthLand's town ground (keep in step with scripts/earth_land.gd)
CREEK = [(-104, -77), (-100, -55), (-95, -35), (-90, -17), (-85, 0), (-89, 16), (-95, 32), (-101, 46),
         (-103, 58), (-106, 80), (-108, 112)]
TOWN_SMOOTH = 7.0          # metres: how much the town's real ground is smoothed (big soft swells, no bumps)
TOWN_MAX = 7.0             # metres: the most the town's open ground rises (higher real ground is squeezed under this)
BUILT_CLEAR = 2.5          # metres round anything built that stay perfectly flat...
BUILT_RUN = 12.0           # ...then how far the ground takes to rise to the real shape...
BUILT_GRADE = 0.3          # ...and never steeper than this away from it (0.3 is 17 degrees), so a board rolls up
NEAR, NEAR_STEP = 700, 4
FAR, FAR_STEP = 4200, 40


def merc(lat, lon, z):
    n = 2 ** z * 256
    x = (lon + 180.0) / 360.0 * n
    s = math.sin(math.radians(lat))
    y = (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n
    return x, y


class Dem:
    """Elevation at any real point, from the tiles of one zoom level (fetched as needed)."""

    def __init__(self, z, cache):
        self.z, self.cache, self.tiles = z, cache, {}

    def tile(self, tx, ty):
        key = (tx, ty)
        if key not in self.tiles:
            path = os.path.join(self.cache, f"{self.z}_{tx}_{ty}.png")
            if not os.path.exists(path):
                os.makedirs(self.cache, exist_ok=True)
                with urllib.request.urlopen(URL.format(z=self.z, x=tx, y=ty), timeout=60) as r:
                    open(path, "wb").write(r.read())
            a = np.asarray(Image.open(path).convert("RGB")).astype(np.float64)
            self.tiles[key] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
        return self.tiles[key]

    def at(self, px, py):
        # Bilinear, in this zoom's global pixel coordinates (pixel centres at +0.5)
        px, py = px - 0.5, py - 0.5
        ix, iy = math.floor(px), math.floor(py)
        fx, fy = px - ix, py - iy
        v = [[self._px(ix + i, iy + j) for i in (0, 1)] for j in (0, 1)]
        return (v[0][0] * (1 - fx) + v[0][1] * fx) * (1 - fy) + (v[1][0] * (1 - fx) + v[1][1] * fx) * fy

    def _px(self, x, y):
        return self.tile(x // 256, y // 256)[y % 256, x % 256]


def game_to_px(dem, x, z):
    # Real metres east/south of the town's middle -> this zoom's pixels (Web Mercator is stretched by 1/cos(lat))
    cx, cy = merc(LAT0, LON0, dem.z)
    x, z = x * math.cos(ROT) + z * math.sin(ROT), -x * math.sin(ROT) + z * math.cos(ROT)
    m_per_px = 40075016.686 * math.cos(math.radians(LAT0)) / (2 ** dem.z * 256)
    return cx + x / m_per_px, cy + z / m_per_px


def sample(dem, xs, zs):
    out = np.zeros((len(zs), len(xs)))
    for j, z in enumerate(zs):
        for i, x in enumerate(xs):
            out[j, i] = dem.at(*game_to_px(dem, x, z))
    return out


def blur(a, sigma):
    # Separable gaussian, edges held
    r = int(math.ceil(sigma * 3))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    p = np.pad(a, r, mode="edge")
    p = np.apply_along_axis(lambda v: np.convolve(v, k, mode="valid"), 1, p)
    return np.apply_along_axis(lambda v: np.convolve(v, k, mode="valid"), 0, p)


def distance_to(mask):
    # Distance (in cells) from every cell to the nearest True cell: two-pass chamfer, good enough for a run-out
    INF = 1e9
    d = np.where(mask, 0.0, INF)
    h, w = d.shape
    a, b = 1.0, math.sqrt(2)
    for j in range(h):
        for i in range(w):
            v = d[j, i]
            if j > 0:
                v = min(v, d[j - 1, i] + a)
                if i > 0: v = min(v, d[j - 1, i - 1] + b)
                if i < w - 1: v = min(v, d[j - 1, i + 1] + b)
            if i > 0: v = min(v, d[j, i - 1] + a)
            d[j, i] = v
    for j in range(h - 1, -1, -1):
        for i in range(w - 1, -1, -1):
            v = d[j, i]
            if j < h - 1:
                v = min(v, d[j + 1, i] + a)
                if i > 0: v = min(v, d[j + 1, i - 1] + b)
                if i < w - 1: v = min(v, d[j + 1, i + 1] + b)
            if i < w - 1: v = min(v, d[j, i + 1] + a)
            d[j, i] = v
    return d


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def pack(grid, x0, z0, step):
    v = np.clip(np.round((grid + 200.0) * 100.0), 0, 65535).astype("<u2")
    return {"x0": x0, "z0": z0, "step": step, "w": int(grid.shape[1]), "d": int(grid.shape[0]),
            "data": base64.b64encode(v.tobytes()).decode("ascii")}


def main():
    cache = os.path.join(HERE, ".dem_cache")
    if "--cached" in sys.argv:
        cache = sys.argv[sys.argv.index("--cached") + 1]
    fine, coarse = Dem(14, cache), Dem(12, cache)

    # The brook's level where it passes the town: the lowest real ground near each point of the creek's line
    lows = []
    for (cx, cz) in CREEK[1:-1]:
        lows.append(min(fine.at(*game_to_px(fine, cx + dx, cz + dz)) for dx in range(-24, 25, 4) for dz in (-4, 0, 4)))
    base = float(np.median(lows))
    print(f"brook level {base:.1f} m above sea level (range along the creek {min(lows):.1f}..{max(lows):.1f})")

    # The town: the real ground smoothed, kept above the brook, squeezed under TOWN_MAX, flat where things are built
    xs, zs = np.arange(X0, X1 + 1), np.arange(Z0, Z1 + 1)
    real = sample(fine, xs, zs) - base
    town = blur(np.maximum(real, 0.0), TOWN_SMOOTH)
    town = TOWN_MAX * np.tanh(town / TOWN_MAX)
    built = np.zeros(town.shape, bool)
    if os.path.exists(BUILT):
        for (ax, az, bx, bz) in json.load(open(BUILT))["rects"]:
            i0, i1 = max(int(math.floor(ax)) - X0, 0), min(int(math.ceil(bx)) - X0, X1 - X0)
            j0, j1 = max(int(math.floor(az)) - Z0, 0), min(int(math.ceil(bz)) - Z0, Z1 - Z0)
            if i1 >= i0 and j1 >= j0:
                built[j0:j1 + 1, i0:i1 + 1] = True
        print(f"{int(built.sum())} m² of the town is built on and stays flat")
    else:
        print("no tools/earth_built.json yet: run tools/dump_earth_built.gd first; the town has no flat ground")
    if built.any():
        dist = distance_to(built)
        town = town * smoothstep(BUILT_CLEAR, BUILT_CLEAR + BUILT_RUN, dist)
        # Where the real ground is high right next to something built, the run-out above is too short: hold it under
        # a steady grade from the flat edge (a soft minimum, so there's no crease), smooth, and keep the flat flat
        grade = np.maximum(dist - BUILT_CLEAR, 0.0) * BUILT_GRADE
        k = 1.5
        town = -k * np.logaddexp(-town / k, -grade / k)
        town = np.maximum(town, 0.0)
        town = blur(town, 2.0) * (dist > BUILT_CLEAR * 0.5)
    slope = np.degrees(np.arctan(np.hypot(*np.gradient(town))))
    print(f"town: highest {town.max():.1f} m, steepest {slope.max():.0f} degrees")

    nx = np.arange(-NEAR, NEAR + 1, NEAR_STEP)
    near = sample(fine, nx, nx) - base
    fx = np.arange(-FAR, FAR + 1, FAR_STEP)
    far = sample(coarse, fx, fx) - base
    print(f"near: {near.min():.0f}..{near.max():.0f} m, far: {far.min():.0f}..{far.max():.0f} m")

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    json.dump({"source": "USGS 3DEP via AWS Terrain Tiles; Washington Depot, CT", "lat": LAT0, "lon": LON0,
               "brook_level": round(base, 2),
               "town": pack(town, X0, Z0, 1), "near": pack(near, -NEAR, -NEAR, NEAR_STEP),
               "far": pack(far, -FAR, -FAR, FAR_STEP)}, open(OUT, "w"))
    print(f"wrote {OUT} ({os.path.getsize(OUT) // 1024} KB)")


if __name__ == "__main__":
    main()
