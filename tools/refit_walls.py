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
ROOT = Path(__file__).resolve().parent.parent / "Godot Project" / "my-world"
B = json.load(open(ROOT / "models" / "buildings" / "boxes.json", encoding="utf-8"))[KEY]
SX, SY, SZ = B["size"]
# How far the model's walls stand outside the old walls (the room's own outer faces are the old walls)
MARGIN = 0.08
# Below this the model is its base or steps: cut away whatever of it stands outside the walls' footprint
BASE_TOP = 0.45
# The base may reach this far past the footprint of what stands on it
BASE_KEEP = 0.4
# How far the model may reach past the old walls: (sides, front, back). The ground round them is flat for 2.5 m
# (tools/make_earth_relief.py BUILT_CLEAR) and then rolls, except at the front, where the street is; test_earth checks
# the corners of each model's box, so the back and sides are kept tighter than that (tools/dump_flat_round.gd shows
# how far the flat ground reaches round a building, and whether a model's box corners roll)
REACH_MAX = (2.2, 6.5, 1.4)
# The most a model may be grown to hide its room (more and it no longer looks like its picture: say so instead)
GROW_MAX = 1.6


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
        for f in [i / 10 for i in range(-9, 10)]:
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


def bad_of(t, pts, k):
    # How many of the points have no model between them and the street (looking in from 30 m out)
    bad = 0
    for p, d in pts:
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


t = tree()
walls, roof = room_points(0.0)
n_all = len(walls) + len(roof)
k0 = (0.0, 1.0, 1.0, 0.0, 0.0, 1.0)
print("BEFORE", B["building"], "pokes", bad_of(t, walls, k0) + bad_of(t, roof, k0), "of", n_all)

# The model may stand a few degrees turned and off-centre (image-to-3D doesn't square it up). Try each small turn and
# shift, and for each find the least growth (the same both ways, then each way on its own) that keeps the room hidden.
walls_m, roof_m = room_points(MARGIN)
OK = max(1, len(walls_m) // 100)  # a point or two seen through a gap between porch posts is fine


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
step = max(SX, SZ) / 40
# A model whose walls are lower than the room (its roof slopes down where the room's top corners are) needs to grow
# upward too, so each height is tried with the turns and shifts, and the least growth all told wins
for sy in (1.0, 1.1, 1.2, 1.3):
    for yaw_d in range(-6, 7):
        for ix in range(-4, 5):
            for iz in range(-4, 5):
                # Grow both ways together first
                lo_s, hi_s = 1.0, GROW_MAX
                kk = [math.radians(yaw_d), hi_s, hi_s, ix * step, iz * step, sy]
                if bad_of(t, walls_m, kk) > OK:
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
    print("NOFIT", B["building"], "no turn, shift and growth up to", GROW_MAX, "hides the room")
    sys.exit(1)
# Then let each way shrink back on its own as far as it can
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
apply(best)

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
        # Nothing may stand past the flat ground round the old walls (REACH_MAX): by the middle of each face, so
        # the big flat faces of a wall at the limit stay whole, but by every corner for the base's big flat faces
        low = max(g[1] for g in gs) <= BASE_TOP
        if any(abs(x) > SX / 2 + REACH_MAX[0] or z > SZ / 2 + REACH_MAX[1] or z < -SZ / 2 - REACH_MAX[2]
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
print("AFTER", B["building"], "pokes", bad_of(t, walls, k0) + bad_of(t, roof, k0), "of", n_all, "base faces cut", cut)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False)
print("REFIT done", OUT)
