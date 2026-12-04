"""
Builds terrain/bojnice_relief.json: the real hillside behind Bojnice Castle (Bojnice, Slovakia), the castle the Void's
castle school is built from, for the open ground behind the castle (scripts/castle_land.gd, used by
tools/build_town.gd height() and by scripts/void_land.gd past the north wall).

    python tools/make_bojnice_relief.py                  (downloads the elevation tiles, keeps them in tools/.dem_cache)
    python tools/make_bojnice_relief.py --cached DIR     (uses tiles already saved in DIR)

Elevation: AWS Terrain Tiles, read the same way as tools/make_earth_relief.py does for Earth.

What the real ground there is like (checked 4 Dec 2026): Bojnice Castle doesn't stand on a knoll of its own. It sits
on a hillside that falls gently (about 6 in 100) to the town in the southeast and climbs into the hills to the
northwest, about 11 m in the first 110 m. The Void's castle stands on a made-up rock over the town with the open fields
behind it, so (Hayden's pick, 4 Dec: "Gentle real slope behind it") only that climb is used, behind the castle:
  - The real land is turned so its uphill (northwest) runs straight back from the castle (game -z), away from the
    town, and anchored so the castle's real spot is 0.
  - Only ground above the castle's spot counts (it only ever raises), squeezed (SCALE, then softly capped at TOP) so
    it is a gentle slope a board rolls up, and it fades in behind the castle (BEHIND), so nothing in the town moves.
  - Level pads (PADS) stay at 0 where things are set at a fixed height or must meet another level: the way into the
    Midnight Quarter, the Dusk Quarter's mouth, the Backwards Watch, the saucer blueprint, the Sky Swing, the Frozen Moment's portal and the
    Agent of Chaos's walk.
  - The castle's rock is drawn over it as before (build_town.gd takes the higher of the two), so its cliff, ramp and
    waterfalls stay; behind it the cliff is just shorter where the hill has risen.

What comes out: {"rise": grid} with grid {x0, z0, step, w, d, data}, data base64 of little-endian uint16,
height = value / 100 - 200. The grid runs a little past the walls so the land outside can meet it.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_earth_relief as er  # noqa: E402  (the tile reader, sampler and packer are shared)

OUT = os.path.join(os.path.dirname(HERE), "terrain", "bojnice_relief.json")
CASTLE_REAL = (48.7800, 18.5775)        # the castle's middle (tools/fetch_bojnice.py LAT0, LON0)
CASTLE = (15.0, -150.0)                 # the castle hill's middle in the Void (build_town.gd CASTLE_HILL)
UPHILL = math.radians(315.0)            # the real land climbs this way (bearing from north) behind the castle
GRID_X, GRID_Z, STEP = (-170, 170), (-300, -90), 2
SCALE = 0.5                             # the real climb, halved...
TOP = 6.0                               # ...and never more than about this high
BEHIND = (-140.0, -195.0)               # it fades in from the first z to the second (the castle's middle is -150)
WALL_Z = -260.0                         # the town's north wall (build_town.gd Z_MIN)
# Level pads: (x, z) to (x, z) (a line, or one spot twice), half width, run-out
PADS = [
    ((-20.0, -232.0), (-20.0, -300.0), 14.0, 34.0),   # the Midnight Quarter's gate and its pass (quarters.gd, void_land.gd)
    ((-146.0, -222.0), (-170.0, -222.0), 14.0, 30.0),  # the Dusk Quarter's mouth
    ((122.0, -196.0), (122.0, -196.0), 4.0, 14.0),     # the Backwards Watch (watches.gd: a fixed height)
    ((112.0, -186.0), (112.0, -186.0), 4.0, 14.0),     # the saucer blueprint (schematics.gd: set at 0, then dropped)
    ((104.0, -180.0), (128.0, -232.0), 10.0, 24.0),    # the Agent of Chaos's walk in the far field (chaos_giant.gd)
    ((10.0, -240.0), (10.0, -240.0), 8.0, 24.0),      # the Sky Swing (hidden_places.gd: wants level ground round it)
    ((46.0, -226.0), (46.0, -226.0), 8.0, 24.0),      # the Frozen Moment's portal (portals.gd)
]


def seg_dist(X, Z, a, b):
    vx, vz = b[0] - a[0], b[1] - a[1]
    t = np.clip(((X - a[0]) * vx + (Z - a[1]) * vz) / max(vx * vx + vz * vz, 1e-3), 0, 1)
    return np.hypot(X - a[0] - t * vx, Z - a[1] - t * vz)


def main():
    cache = os.path.join(HERE, ".dem_cache")
    if "--cached" in sys.argv:
        cache = sys.argv[sys.argv.index("--cached") + 1]
    dem = er.Dem(15, cache)
    er.LAT0, er.LON0, er.ROT = CASTLE_REAL[0], CASTLE_REAL[1], 0.0
    # Game "back" (-z) is the real uphill; game +x is a quarter turn clockwise from it, as on a map
    back = (math.sin(UPHILL), -math.cos(UPHILL))        # the uphill as (east, south)
    right = (-back[1], back[0])

    def real(x, z):
        bx, rx = CASTLE[1] - z, x - CASTLE[0]            # metres behind the castle, metres to its right
        e = back[0] * bx + right[0] * rx
        s = back[1] * bx + right[1] * rx
        return dem.at(*er.game_to_px(dem, e, s))

    xs = np.arange(GRID_X[0], GRID_X[1] + 1, STEP)
    zs = np.arange(GRID_Z[0], GRID_Z[1] + 1, STEP)
    X, Z = np.meshgrid(xs, zs)
    raw = np.array([[real(x, z) for x in xs] for z in zs])
    raw = er.blur(raw, 3.0) - real(*CASTLE)
    rise = np.maximum(raw, 0.0) * SCALE
    rise = TOP * np.tanh(rise / TOP)                    # a soft cap: low ground keeps its real shape
    rise *= er.smoothstep(BEHIND[0], BEHIND[1], Z)
    for a, b, half, run in PADS:
        rise *= er.smoothstep(half, half + run, seg_dist(X, Z, a, b))
    gz, gx = np.gradient(rise, STEP)
    steep = np.degrees(np.arctan(np.hypot(gx, gz)))[(Z >= WALL_Z) & (np.abs(X) <= 150)]
    at_wall = rise[np.argmin(np.abs(zs - WALL_Z))]
    print(f"rise: up to {rise.max():.1f} m, steepest {steep.max():.1f} degrees inside the walls; along the north wall "
          f"{at_wall.min():.1f}..{at_wall.max():.1f} m")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    json.dump({"source": "AWS Terrain Tiles; Bojnice Castle, Slovakia", "lat": CASTLE_REAL[0], "lon": CASTLE_REAL[1],
               "rise": er.pack(rise, GRID_X[0], GRID_Z[0], STEP)}, open(OUT, "w"))
    print(f"wrote {OUT} ({os.path.getsize(OUT) // 1024} KB)")


if __name__ == "__main__":
    main()
