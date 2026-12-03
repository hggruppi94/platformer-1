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
