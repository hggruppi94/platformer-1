# Refits an AI-made building model by its walls, not its outline (5 Dec 2026: the Fire Station, Hardware Store, Corner
# Market, School and Maple Inn were held back because the room insides.gd builds inside them showed through from the
# street). fit_building.py's box fits a model's whole outline, and these models stand on wide flat bases, so the base
# took up the box and the walls came out far narrower than the room. Growing the whole model made the base and roof
# huge, and the models also stand a few degrees turned and off-centre. Here the fit is judged by what you'd see: rays
# come in from the street to points just outside the room's walls and ceiling, and each must meet the model first.
# Every small turn and shift is tried, each with the least growth (both ways, then each way on its own) that hides
# the room, and the least growth wins; the roof grows upward only if the ceiling would show. The roof grows with its
# walls and stays in proportion. Then the flat base past the building's footprint is cut away (the street is the
# ground now). A model that would need growing past GROW_MAX is reported (NOFIT) and left alone.
#
#   blender -b --python tools/refit_walls.py -- <res path of the model, as in boxes.json> <in.glb> <out.glb>
#
# Sizes are Godot's (the front +Z, up +Y; Godot x, y, z is Blender x, -z, y).
import bpy, bmesh, json, math, sys
from pathlib import Path
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
KEY, SRC, OUT = a[0], a[1], a[2]
# (an optional 4th argument: the most it may grow, in place of GROW_MAX)
ROOT = Path(__file__).resolve().parent.parent / "Godot Project" / "my-world"
B = json.load(open(ROOT / "models" / "buildings" / "boxes.json", encoding="utf-8"))[KEY]
SX, SY, SZ = B["size"]
# How far the model's walls stand outside the old walls (the room's own outer faces are the old walls)
MARGIN = 0.2
# Below this the model is its base or steps: cut away whatever of it stands outside the walls' footprint
BASE_TOP = 0.45
# The base may reach this far past the footprint of what stands on it
BASE_KEEP = 0.4
# How far the model may reach past the old walls: (sides, front, back). The ground round them is flat for 2.5 m
# (tools/make_earth_relief.py BUILT_CLEAR) and then rolls, except at the front, where the street is; test_earth checks
# the corners of each model's box, so the back and sides are kept tighter than that (tools/dump_flat_round.gd shows
# how far the flat ground reaches round a building, and whether a model's box corners roll)
REACH_MAX = (2.2, 6.5, 1.4)
# Each building's own: models/buildings/flat_round.json (tools/dump_flat_round.gd) says how far the ground is flat on
# each side, and the model may reach to a metre short of that (no more than the front's 6.5 m). Left, right, front, back.
REACH = [REACH_MAX[0], REACH_MAX[0], REACH_MAX[1], REACH_MAX[2]]
_flat_file = ROOT / "models" / "buildings" / "flat_round.json"
if _flat_file.exists():
    _flat = json.load(open(_flat_file, encoding="utf-8")).get(B["building"])
    if _flat:
        REACH = [min(_flat[k] - 1.0, REACH_MAX[1]) for k in ("left", "right", "front", "back")]
# REACH_CAP (an environment setting, metres): a tighter limit at the sides and back (the front is the street), for a model whose flat base spreads wide
# (the original Hardware Store's, whose corners came down on rolling ground)
import os
if os.environ.get("REACH_CAP"):
    REACH = [r if i == 2 else min(r, float(os.environ["REACH_CAP"])) for i, r in enumerate(REACH)]
print("REACH left %.1f right %.1f front %.1f back %.1f" % tuple(REACH))
# The most a model may be grown to hide its room. It grows about as much each way, so it keeps its picture's shape;
# the models come out of prop_remesh.py fitted to a box with room for porches and roofs, so their walls are often
# far smaller than the room (the Blastoff House's about half)
GROW_MAX = float(a[3]) if len(a) > 3 else 2.6
# "backed" (a 5th argument): for a model with gaps in its sides or back (5 Dec 2026: the rebuilt Library, Hardware
# Store and School came out of Pixal3D with open notches and see-through gaps that no growth closes). Only the front,
# which faces the street, must hide the room by itself; on the other sides it's enough that the room stands inside the
# model's outline at that height, and a plain wall in the model's own colour (the backing) goes just outside the room,
# so a gap shows a wall, not the shop's wallpaper.
BACKED = len(a) > 4 and a[4] in ("backed", "shrink")
# "shrink" (5 Dec 2026, Hayden's pick for the Library, Hardware Store and School): the model keeps its size, and the
# room is made smaller to fit inside it instead (the same search, then the growth it found is taken off the room, not
# put on the model). A 6th argument is the model's height over its width as drawn (prop_remesh.py's box squashes it
# to the old building's height), and it's stood back up to that first. Prints ROOM: the size the room must become.
SHRINK = len(a) > 4 and a[4] == "shrink"
TALL = float(a[5]) if SHRINK and len(a) > 5 else 0.0
# How far the model is sunk into the ground
SINK = 0.15


def g2b(x, y, z):
    return Vector((x, -z, y))


def b2g(v):
    return (v.x, v.z, -v.y)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in meshes:
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)


def tree():
    bm = bmesh.new()
    for o in meshes:
        bm.from_mesh(o.data)
    t = BVHTree.FromBMesh(bm)
    bm.free()
    return t


def room_points(margin):
    # Points just outside the room's walls and ceiling, each with the way out from it
    pts = []
    for h in (0.6, SY * 0.35, SY * 0.65, SY * 0.95):
        for f in [i / 10 for i in range(-10, 11)]:  # out to the very corners
            pts.append(((SX / 2 + margin, h, f * SZ / 2), (1, 0, 0)))
            pts.append(((-SX / 2 - margin, h, f * SZ / 2), (-1, 0, 0)))
            pts.append(((f * SX / 2, h, SZ / 2 + margin), (0, 0, 1)))
            pts.append(((f * SX / 2, h, -SZ / 2 - margin), (0, 0, -1)))
    roof = []
    for fx in [i / 5 for i in range(-4, 5)]:
        for fz in [i / 5 for i in range(-4, 5)]:
            roof.append(((fx * SX / 2, SY + margin, fz * SZ / 2), (0, 1, 0)))
    return pts, roof


def to_model(p, k):
    # A game-space point back into the untouched model's space, for the fit k = (yaw, sx, sz, cx, cz, sy)
    yaw, sx, sz, cx, cz, sy = k
    x, y, z = (p[0] - cx) / sx, p[1] / sy, (p[2] - cz) / sz
    c, s = math.cos(-yaw), math.sin(-yaw)
    return (c * x + s * z, y, -s * x + c * z)


_hulls = {}


def _hull(pts):
    # The 2D convex hull (monotone chain), anticlockwise
    pts = sorted(set(pts))
    if len(pts) < 3:
        return pts

    def cross(o, a_, b_):
        return (a_[0] - o[0]) * (b_[1] - o[1]) - (a_[1] - o[1]) * (b_[0] - o[0])
    lo, up = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(up) >= 2 and cross(up[-2], up[-1], p) <= 0:
            up.pop()
        up.append(p)
    return lo[:-1] + up[:-1]


def in_outline(q):
    # Whether a model-space point stands inside the outline (seen from above) of the model at about its height (or a\n    # little above: the Library's back wing stops short of the ground, and the backing fills under it)
    key = round(q[1] * 4) / 4
    if key not in _hulls:
        _hulls[key] = _hull([(round(g[0], 2), round(g[2], 2)) for g in model_g if key - 0.75 < g[1] < key + 1.75])
    h = _hulls[key]
    if len(h) < 3:
        return False
    for i in range(len(h)):
        x0, z0 = h[i]
        x1, z1 = h[(i + 1) % len(h)]
        if (x1 - x0) * (q[2] - z0) - (z1 - z0) * (q[0] - x0) < 0:
            return False
    return True


FRONT_OPEN = float(os.environ.get("FRONT_OPEN", "0"))


def bad_of(t, pts, k):
    # How many of the points have no model between them and the street (looking in from 30 m out)
    bad = 0
    for p, d in pts:
        if BACKED and d[2] < 0.5 and d[1] < 0.5 and in_outline(to_model(p, k)):
            continue
        # A walk-in building's doorway is cut through the model anyway (fit_building.py door): the room shows there
        if BACKED and d[2] > 0.5 and B.get("kind") == "walk_in" and abs(p[0] - B["door_at"][0]) < B["door"][0] / 2 + 0.6 \
                and p[1] < B["door"][1] + 0.4:
            continue
        # FRONT_OPEN: a shop front that's open below this height (a display window, a porch) may show its room, the
        # way you'd look into a real shop
        if d[2] > 0.5 and p[1] < FRONT_OPEN:
            continue
        o = to_model((p[0] + d[0] * 30, p[1] + d[1] * 30, p[2] + d[2] * 30), k)
        q = to_model(p, k)
        a_, b_ = g2b(*o), g2b(*q)
        dist = (b_ - a_).length
        hit, _, _, hd = t.ray_cast(a_, (b_ - a_).normalized(), dist)
        if hit is None or hd > dist - 0.01:
            bad += 1
    return bad


def apply(k):
    yaw, sx, sz, cx, cz, sy = k
    c, s = math.cos(yaw), math.sin(yaw)
    for o in meshes:
        for v in o.data.vertices:
            x, y, z = b2g(v.co)
            x, z = c * x + s * z, -s * x + c * z
            v.co = g2b(sx * x + cx, sy * y, sz * z + cz)
        o.data.update()


if TALL > 0.0:
    _xs = [v.co.x for o in meshes for v in o.data.vertices]
    _zs = [v.co.z for o in meshes for v in o.data.vertices]
    _up = TALL * (max(_xs) - min(_xs)) / (max(_zs) - min(_zs))
    for o in meshes:
        for v in o.data.vertices:
            v.co.z = min(_zs) + (v.co.z - min(_zs)) * _up
        o.data.update()
    print("STOOD UP x %.2f to %.1f m tall" % (_up, (max(_zs) - min(_zs)) * _up))
# Start from the walls' middle: a model fitted to fit_building.py's box (which reaches further out at the front, for
# porches and steps) has its walls well forward of the room, further than the shifts tried below reach. The middle of
# what stands at wall height (its 2% strays left out) goes over the room's middle first.
band = [b2g(v.co) for o in meshes for v in o.data.vertices]
band = [g for g in band if SY * 0.3 < g[1] < SY * 0.8]
if band:
    bx = sorted(g[0] for g in band)
    bz = sorted(g[2] for g in band)
    k2 = max(1, len(bx) // 50)
    c0x, c0z = (bx[k2] + bx[-k2]) / 2, (bz[k2] + bz[-k2]) / 2
    for o in meshes:
        for v in o.data.vertices:
            x, y, z = b2g(v.co)
            v.co = g2b(x - c0x, y, z - c0z)
        o.data.update()
    print("CENTRE moved %.2f %.2f" % (-c0x, -c0z))

t = tree()
model_g = [b2g(v.co) for o in meshes for v in o.data.vertices]
walls, roof = room_points(0.0)
n_all = len(walls) + len(roof)
k0 = (0.0, 1.0, 1.0, 0.0, 0.0, 1.0)
print("BEFORE", B["building"], "pokes", bad_of(t, walls, k0) + bad_of(t, roof, k0), "of", n_all)

# The model may stand a few degrees turned and off-centre (image-to-3D doesn't square it up). Try each small turn and
# shift, and for each find the least growth (the same both ways, then each way on its own) that keeps the room hidden.
walls_m, roof_m = room_points(MARGIN)
OK = max(1, len(walls_m) // 100)  # a point or two seen through a gap between porch posts is fine
# (SEEN_OK raises that for a shop whose low front is mostly window and door, where a glimpse of the room is the point)
OK = int(os.environ.get("SEEN_OK", OK))


def least(k, i, lo, hi):
    # The smallest value of fit part i (between lo and hi) that leaves at most OK points showing
    k = list(k)
    k[i] = hi
    if bad_of(t, walls_m, k) > OK:
        return None
    for _ in range(7):
        k[i] = (lo + hi) / 2
        if bad_of(t, walls_m, k) > OK:
            lo = k[i]
        else:
            hi = k[i]
    k[i] = hi
    return k


best = None
fewest = (10 ** 9, None)  # the fewest points seen at full growth, reported when nothing fits
# INNER (with shrink): skip the street-view search and make the room the biggest box that stands inside the model's
# outline at every height of the room, a wall's thickness in. It's for models the search can't read (My Home, the
# Bakery and the Blastoff House have open porches, awnings and gaps all round, so the search shrank their rooms to a
# cupboard); the backing plugs whatever gaps are left.
INNER = SHRINK and os.environ.get("INNER", "") == "1"
if INNER:
    # The model's cross-section at each height: where its edges cross that height (a big wall face may have no corner
    # anywhere near it)
    _eg = []
    for o in meshes:
        vs = [b2g(v.co) for v in o.data.vertices]
        _eg += [(vs[e.vertices[0]], vs[e.vertices[1]]) for e in o.data.edges]
    _bands = []
    h0 = 0.3
    while h0 < SY * 0.8:
        _cut = []
        for p0, p1 in _eg:
            if (p0[1] - h0) * (p1[1] - h0) < 0:
                u = (h0 - p0[1]) / (p1[1] - p0[1])
                _cut.append((round(p0[0] + u * (p1[0] - p0[0]), 2), round(p0[2] + u * (p1[2] - p0[2]), 2)))
        _hb = _hull(_cut)
        if len(_hb) >= 3:
            _bands.append(_hb)
        h0 += 0.5
    IN_M = float(os.environ.get("INNER_MARGIN", "0.3"))

    def _fits(edges, rx, rz, w, d):
        for sx_ in (-1, 1):
            for sz_ in (-1, 1):
                x, z = rx + sx_ * w / 2, rz + sz_ * d / 2
                for es in edges:
                    for (x0, z0), (x1, z1) in es:
                        ln = math.hypot(x1 - x0, z1 - z0) or 1.0
                        if ((x1 - x0) * (z - z0) - (z1 - z0) * (x - x0)) / ln < IN_M:
                            return False
        return True

    # The model may stand turned on its ground (the Bakery's walls came out of image-to-3D a third of the way round),
    # so each turn up to 45 degrees either way is tried, and the one that gives the biggest room wins: the model is
    # then turned by it, square to the street.
    top = (0.0, 0.0, 0.0, 0.0, 0.0)
    for yaw_d in range(-45, 46, 5):
        c_, s_ = math.cos(math.radians(yaw_d)), math.sin(math.radians(yaw_d))
        edges = []
        for h in _bands:
            hr = [(c_ * x + s_ * z, -s_ * x + c_ * z) for x, z in h]
            edges.append([(hr[i], hr[(i + 1) % len(hr)]) for i in range(len(hr))])
        for rx in [i * 0.5 for i in range(-4, 5)]:
            for rz in [i * 0.5 for i in range(-4, 5)]:
                w = SX
                while w > 2.0:
                    if w * SZ > top[2] * top[3] and _fits(edges, rx, rz, w, 2.0):
                        lo_d, hi_d = 2.0, SZ
                        for _ in range(8):
                            m = (lo_d + hi_d) / 2
                            if _fits(edges, rx, rz, w, m):
                                lo_d = m
                            else:
                                hi_d = m
                        if w * lo_d > top[2] * top[3]:
                            top = (rx, rz, w, lo_d, math.radians(yaw_d))
                    w -= 0.25
    print("INNER room %.2f x %.2f at %.2f %.2f, turned %.0f deg, from %d heights" % (top[2], top[3], top[0], top[1],
          math.degrees(top[4]), len(_bands)))
    if top[2] == 0.0:
        print("NOFIT", B["building"], "no room fits inside the model's outline")
        sys.exit(1)
    best = [top[4], SX / top[2], SZ / top[3], -top[0] * SX / top[2], -top[1] * SZ / top[3], 1.0]
step = max(SX, SZ) / 40
# A room that shrinks may also slide further back from a deep porch or awning, so its shifts reach three times as far
# (in coarser steps, so the search takes no longer)
if SHRINK:
    step *= 3
# A model whose walls are lower than the room (its roof slopes down where the room's top corners are) needs to grow
# upward too, so each height is tried with the turns and shifts, and the least growth all told wins
for sy in (() if INNER else (1.0, 1.1, 1.2, 1.3)):
    for yaw_d in range(-6, 7):
        for ix in range(-4, 5):
            for iz in range(-4, 5):
                # Grow both ways together first
                lo_s, hi_s = 1.0, GROW_MAX
                kk = [math.radians(yaw_d), hi_s, hi_s, ix * step, iz * step, sy]
                n_bad = bad_of(t, walls_m, kk)
                if n_bad < fewest[0]:
                    fewest = (n_bad, list(kk))
                if n_bad > OK:
                    continue
                for _ in range(7):
                    m = (lo_s + hi_s) / 2
                    kk[1] = kk[2] = m
                    if bad_of(t, walls_m, kk) > OK:
                        lo_s = m
                    else:
                        hi_s = m
                kk[1] = kk[2] = hi_s
                if best is None or hi_s * hi_s * sy < best[1] * best[2] * best[5] - 1e-6:
                    best = kk
if best is None:
    print("NOFIT", B["building"], "no turn, shift and growth up to", GROW_MAX, "hides the room; fewest seen",
          fewest[0], "of", len(walls_m), "at turn %.0f, height %.1f" % (math.degrees(fewest[1][0]), fewest[1][5]))
    _where = {}
    for p, d in walls_m:
        if bad_of(t, [(p, d)], fewest[1]):
            key = (round(p[1], 1), d)
            _where[key] = _where.get(key, 0) + 1
            if _where[key] == 1:
                _q = to_model(p, fewest[1])
                print("  e.g.", key, "model point %.2f %.2f %.2f" % _q, "inside", in_outline(_q))
                print("  hull", _hulls.get(round(_q[1] * 4) / 4))
    print("NOFIT where (height, facing): count", sorted(_where.items()))
    for key_, h_ in sorted(_hulls.items()):
        if h_:
            print("  outline at %.2f: x %.1f..%.1f z %.1f..%.1f, %d corners" % (key_, min(p[0] for p in h_), max(p[0] for p in h_),
                  min(p[1] for p in h_), max(p[1] for p in h_), len(h_)))
    print("  model y from %.2f to %.2f" % (min(g[1] for g in model_g), max(g[1] for g in model_g)))
    sys.exit(1)
# Then let each way shrink back on its own as far as it can
if not INNER:
    best = least(best, 1, 1.0, best[1]) or best
    best = least(best, 2, 1.0, best[2]) or best
# And the roof: grow upward only if the room's ceiling would show through it
kk = list(best)
lo_y, hi_y = 1.0, 1.5
if bad_of(t, roof_m, kk) > 1:
    kk[5] = hi_y
    for _ in range(7):
        kk[5] = (lo_y + hi_y) / 2
        if bad_of(t, roof_m, kk) > 1:
            lo_y = kk[5]
        else:
            hi_y = kk[5]
    kk[5] = hi_y
best = kk
print("FIT turn %.0f deg, stretch x %.3f z %.3f y %.3f, shift %.2f %.2f" % (math.degrees(best[0]), best[1], best[2],
      best[5], best[3], best[4]))
if SHRINK:
    # The growth comes off the room instead: the room shrinks by it, and the model only turns and shifts (its shift
    # scaled down with the room)
    ROOM = (SX / best[1], SY / best[5], SZ / best[2])
    print("ROOM %.2f %.2f %.2f" % ROOM)
    best = [best[0], 1.0, 1.0, best[3] / best[1], best[4] / best[2], 1.0]
apply(best)
# Sink it a little into the ground: the foot of a model's walls curls in, and the foot of the room's walls showed at
# the corners of the first refits
for o in meshes:
    for v in o.data.vertices:
        v.co.z -= SINK
    o.data.update()

# Cut away the flat base where it spreads past everything standing on it (the porches, steps and posts stay: the
# building's footprint is taken from what stands above the base, its 1% strays left out)
xs = sorted(g[0] for o in meshes for g in (b2g(v.co) for v in o.data.vertices) if BASE_TOP + 0.6 < g[1] < SY)
zs = sorted(g[2] for o in meshes for g in (b2g(v.co) for v in o.data.vertices) if BASE_TOP + 0.6 < g[1] < SY)
k1 = max(1, len(xs) // 100)
fx0, fx1, fz0, fz1 = xs[k1] - BASE_KEEP, xs[-k1] + BASE_KEEP, zs[k1] - BASE_KEEP, zs[-k1] + BASE_KEEP
cut = 0
for o in meshes:
    bm = bmesh.new()
    bm.from_mesh(o.data)
    gone = []
    for f in bm.faces:
        gs = [b2g(v.co) for v in f.verts]
        cx = sum(g[0] for g in gs) / len(gs)
        cz = sum(g[2] for g in gs) / len(gs)
        # Nothing may stand past the flat ground round the old walls (REACH): by the middle of each face, so
        # the big flat faces of a wall at the limit stay whole, but by every corner for the base's big flat faces
        low = max(g[1] for g in gs) <= BASE_TOP
        if any(x < -SX / 2 - REACH[0] or x > SX / 2 + REACH[1] or z > SZ / 2 + REACH[2] or z < -SZ / 2 - REACH[3]
               for x, z in ([(g[0], g[2]) for g in gs] if low else [(cx, cz)])):
            gone.append(f)
            continue
        if max(g[1] for g in gs) > BASE_TOP:
            continue
        if not (fx0 < cx < fx1 and fz0 < cz < fz1):
            gone.append(f)
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    cut += len(gone)
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()

t = tree()
model_g = [b2g(v.co) for o in meshes for v in o.data.vertices]
_hulls.clear()
if SHRINK:
    # From here on the room is the smaller one
    SX, SY, SZ = ROOM
    walls, roof = room_points(0.0)
print("AFTER", B["building"], "pokes", bad_of(t, walls, k0) + bad_of(t, roof, k0), "of", n_all, "base faces cut", cut)
# Where the room still shows (height, which way it faces, along the wall), to judge whether it matters
seen = [(round(p[1], 1), d, round(p[2] if d[0] else p[0], 1)) for p, d in walls + roof if bad_of(t, [(p, d)], k0)]
if seen:
    print("SEEN", seen[:20])
if BACKED:
    # The backing: the room's walls and ceiling, a hand's width further out, in the colour most of the model's walls
    # are (its texture read where its faces stand upright at wall height)
    import statistics
    cols = []
    for o in meshes:
        img = None
        for m in o.data.materials:
            if m and m.use_nodes:
                img = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
                if img:
                    break
        if img is None or not o.data.uv_layers:
            continue
        w, h = img.size
        px = img.pixels[:]
        uv = o.data.uv_layers.active.data
        for poly in list(o.data.polygons)[::7]:
            g = b2g(poly.center)
            if not (SY * 0.2 < g[1] < SY * 0.8) or abs(poly.normal.z) > 0.3:
                continue
            u, v = uv[poly.loop_start].uv
            i = (min(h - 1, max(0, int(v * h))) * w + min(w - 1, max(0, int(u * w)))) * 4
            cols.append(px[i:i + 3])
    col = [statistics.median(c[j] for c in cols) for j in range(3)] if cols else [0.35, 0.3, 0.28]
    print("BACKING colour %.2f %.2f %.2f from %d samples" % (col[0], col[1], col[2], len(cols)))
    bm = bmesh.new()
    e = 0.1
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z  # a unit cube about the origin, in Blender's axes
        gx, gy, gz = x * (SX + 2 * e), (z + 0.5) * (SY + e + SINK) - SINK, -y * (SZ + 2 * e)
        v.co = g2b(gx, gy, gz)
    bm.normal_update()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -0.9], context="FACES")
    me = bpy.data.meshes.new("Backing")
    bm.to_mesh(me)
    bm.free()
    mat = bpy.data.materials.new("Backing")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (col[0], col[1], col[2], 1.0)
    bsdf.inputs["Roughness"].default_value = 0.9
    me.materials.append(mat)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("Backing", me))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False)
print("REFIT done", OUT)
