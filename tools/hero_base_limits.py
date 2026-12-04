# Fixes from the slider-limits check of hero_base (Dec 3 2026: tools/capture_hero_limits.gd), on
# source_art/characters/hero_base.blend, which it saves. CPU only:
#   blender -b source_art/characters/hero_base.blend --python tools/hero_base_limits.py -- <uv dump .npz>
#
#   1. Jaw and chin: their shape keys stopped dead at a line under the chin (every point below z 0.786 fixed), which
#      made a crease and a dark band there at full strength. Each key's movement is smoothed over the surface (the
#      neck above the collar can follow it), keeping its full size, and copied again onto every mesh that carries the
#      body's keys (face parts, hair, shoes), so they stay on the skin.
#   2. The tee's collar: the line between the "Top" and "Skin" faces round the neck followed the AI's painting, a
#      jagged zigzag. It's set again from a smooth curve: the median height of the old line, all round the neck,
#      averaged with its neighbours, and the mesh is cut along that curve so the tee ends in a clean line.
#      Then any small patch of skin in the clothes, or of clothes on the skin (the AI sorted faces by painted
#      colour), takes the material around it.
#   3. A scalp under every hairstyle: the body's own scalp faces where the buzz cut has hair, lifted 0.5 mm off the
#      skin, joined to each style as "Hair Under" (the game colours it a shade darker than the hair), so no skin
#      shows through a ragged hairline or between the afro puffs and buns.
#   4. Writes each body face's UVs and material to the .npz, for tools/hero_base_texture_clean.py.
import bpy, bmesh, sys, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

OUT = sys.argv[sys.argv.index("--") + 1]
body = bpy.data.objects["hero_base"]
me = body.data
kb = me.shape_keys.key_blocks
basis = np.array([v.co[:] for v in me.vertices])
bvh = BVHTree.FromPolygons([tuple(v) for v in basis], [tuple(p.vertices) for p in me.polygons])

# ---------------------------------------------------------------- 1. jaw and chin, smoothed
NECK = 0.74              # below this the keys stay still (the tee)
nbr = [[] for _ in me.vertices]
for e in me.edges:
    a, b = e.vertices
    nbr[a].append(b)
    nbr[b].append(a)
free = basis[:, 2] > NECK
for k in ["jaw", "chin"]:
    d = np.array([v.co[:] for v in kb[k].data]) - basis
    peak = np.linalg.norm(d, axis=1).max()
    for _ in range(25):
        avg = np.array([d[n].mean(0) if n else d[i] for i, n in enumerate(nbr)])
        d = np.where(free[:, None], 0.5 * d + 0.5 * avg, 0.0)
    d *= peak / max(np.linalg.norm(d, axis=1).max(), 1e-9)
    kb[k].data.foreach_set("co", (basis + d).ravel())
    print("SMOOTHED", k, "moved", int((np.linalg.norm(d, axis=1) > 1e-5).sum()), "points")


def surface_delta(p, k_co):
    loc, _n, fi, _d = bvh.find_nearest(Vector(p))
    vs = list(me.polygons[fi].vertices)
    w = poly_3d_calc([Vector(basis[j]) for j in vs], loc)
    return sum(wi * (k_co[j] - basis[j]) for j, wi in zip(vs, w))


kco = {k: np.array([v.co[:] for v in kb[k].data]) for k in ["jaw", "chin"]}
for ob in bpy.data.objects:
    if ob is body or ob.type != "MESH" or not ob.data.shape_keys:
        continue
    okb = ob.data.shape_keys.key_blocks
    if "jaw" not in okb:
        continue
    P = np.array([v.co[:] for v in okb[0].data])
    near = P[:, 2] > NECK - 0.02
    for k in ["jaw", "chin"]:
        Q = P.copy()
        for i in np.nonzero(near)[0]:
            Q[i] = P[i] + surface_delta(P[i], kco[k])
        okb[k].data.foreach_set("co", Q.ravel())
print("RECOPIED jaw and chin")

# ---------------------------------------------------------------- 2. the collar
top = [m.name for m in me.materials].index("Top")
skin = [m.name for m in me.materials].index("Skin")
cent = np.array([np.mean([basis[v] for v in p.vertices], 0) for p in me.polygons])
axis = np.array([0.0, 0.03])
rad = np.linalg.norm(cent[:, :2] - axis, axis=1)
ang = np.arctan2(cent[:, 1] - axis[1], cent[:, 0] - axis[0])
region = (cent[:, 2] > 0.66) & (cent[:, 2] < 0.8) & (rad < 0.1)
mat = np.array([p.material_index for p in me.polygons])
# the old line: every edge between a Top and a Skin face in the region
edge_faces = {}
for p in me.polygons:
    if region[p.index] and mat[p.index] in (top, skin):
        for ek in p.edge_keys:
            edge_faces.setdefault(ek, []).append(p.index)
BINS = 48
heights = [[] for _ in range(BINS)]
for ek, fs in edge_faces.items():
    if len(fs) == 2 and {mat[fs[0]], mat[fs[1]]} == {top, skin}:
        m = (basis[ek[0]] + basis[ek[1]]) / 2
        a = math.atan2(m[1] - axis[1], m[0] - axis[0])
        heights[int((a + math.pi) / (2 * math.pi) * BINS) % BINS].append(m[2])
raw = np.array([np.median(h) if h else np.nan for h in heights])
ok = ~np.isnan(raw)
raw = np.interp(np.arange(BINS), np.nonzero(ok)[0], raw[ok], period=BINS)
curve = raw.copy()
for _ in range(6):
    curve = (np.roll(curve, 1) + curve + np.roll(curve, -1)) / 3
print("COLLAR line", raw.min().round(3), "to", raw.max().round(3), "smoothed", curve.min().round(3), "to", curve.max().round(3))
def line_at(x, y):
    f = (math.atan2(y - axis[1], x - axis[0]) + math.pi) / (2 * math.pi) * BINS
    lo = int(math.floor(f)) % BINS
    t = f - math.floor(f)
    return curve[lo] * (1 - t) + curve[(lo + 1) % BINS] * t


# The mesh is cut along the curve, so the tee ends in a clean line rather than following the triangles' edges (that
# left a row of teeth round the neck, however the faces were sorted): every edge near the neck that crosses the curve
# is split where it crosses (its UVs, weights and shape keys are carried along by the split), each face it ran
# through is joined across, then every face near the line is Top below it and Skin above it.
bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()
bm.faces.ensure_lookup_table()


def side(v):
    return v.co.z - line_at(v.co.x, v.co.y)


near_faces = [f for f in bm.faces if region[f.index] and mat[f.index] in (top, skin)
              and abs(f.calc_center_median().z - line_at(*f.calc_center_median().xy)) < 0.03]
on_line = set()
SNAP = 0.0004            # a point this near the curve already counts as on it (no splinter faces)
for f in near_faces:
    for v in f.verts:
        if abs(side(v)) < SNAP:
            on_line.add(v)
edges = {e for f in near_faces for e in f.edges}
cuts = 0
for e in list(edges):
    a, b = e.verts
    sa, sb = side(a), side(b)
    if a in on_line or b in on_line or sa * sb >= 0:
        continue
    t = sa / (sa - sb)
    _ne, nv = bmesh.utils.edge_split(e, a, t)
    on_line.add(nv)
    cuts += 1
joins = 0
for f in {f for v in on_line for f in v.link_faces}:
    if not f.is_valid:
        continue
    vs = [v for v in f.verts if v in on_line]
    if len(vs) == 2 and not any(set(e.verts) == set(vs) for e in f.edges):
        bmesh.ops.connect_verts(bm, verts=vs)
        joins += 1
changed = 0
for f in bm.faces:
    c = f.calc_center_median()
    if not (0.66 < c.z < 0.8 and math.hypot(c.x - axis[0], c.y - axis[1]) < 0.1) or f.material_index not in (top, skin):
        continue
    d = c.z - line_at(c.x, c.y)
    if abs(d) > 0.03:
        continue
    want = top if d < 0 else skin
    if f.material_index != want:
        f.material_index = want
        changed += 1
bm.to_mesh(me)
bm.free()
me.update()
kb = me.shape_keys.key_blocks
basis = np.array([v.co[:] for v in me.vertices])
nbr = [[] for _ in me.vertices]
for e in me.edges:
    a, b = e.vertices
    nbr[a].append(b)
    nbr[b].append(a)
cent = np.array([np.mean([basis[v] for v in p.vertices], 0) for p in me.polygons])
print("COLLAR cut", cuts, "edges, joined", joins, "faces, faces changed", changed)

# ---------------------------------------------------------------- 2b. stray patches
# The AI sorted faces into skin and clothes by their painted colour, so small patches of "Shorts" and "Top" faces
# sat on the legs and arms (pale lines along the shins) and specks of "Skin" in the clothes. Any patch of one of
# those three smaller than SPECK faces takes the material most of its neighbours have.
SPECK = 60
cloth = {skin, top}
cloth.add([m.name for m in me.materials].index("Shorts"))
face_nbr = [[] for _ in me.polygons]
by_edge = {}
for p in me.polygons:
    for ek in p.edge_keys:
        by_edge.setdefault(ek, []).append(p.index)
for fs in by_edge.values():
    for a in fs:
        for b in fs:
            if a != b:
                face_nbr[a].append(b)
for rnd in range(3):
    mat = np.array([p.material_index for p in me.polygons])
    seen = np.zeros(len(mat), bool)
    fixed = 0
    for f0 in range(len(mat)):
        if seen[f0] or mat[f0] not in cloth:
            continue
        comp = [f0]
        seen[f0] = True
        i = 0
        while i < len(comp):
            for n in face_nbr[comp[i]]:
                if not seen[n] and mat[n] == mat[f0]:
                    seen[n] = True
                    comp.append(n)
            i += 1
        if len(comp) >= SPECK:
            continue
        around = [mat[n] for f in comp for n in face_nbr[f] if mat[n] != mat[f0] and mat[n] in cloth]
        if around:
            want = max(set(around), key=around.count)
            for f in comp:
                me.polygons[f].material_index = int(want)
            fixed += len(comp)
    print("SPECKS round", rnd, "faces changed", fixed)

# ---------------------------------------------------------------- 3. the scalp under every hairstyle
UNDER = 0.0005           # how far off the skin (the styles' own caps sit at about 1 mm: any nearer and they flicker)
src = bpy.data.objects["Hair Buzz Cut"]
under_mat = bpy.data.materials.get("Hair Under")
if under_mat is None:
    under_mat = next(m for m in src.data.materials if m.name == "Hair").copy()
    under_mat.name = "Hair Under"
# Where: the body's own scalp faces under the buzz cut's cap (the cap itself is too coarse to lie under: the skin's
# finer bumps poked through it), lifted UNDER along the skin's normals, so it lies parallel to the skin everywhere
sc = np.array([v.co[:] for v in src.data.vertices])
cap_bvh = BVHTree.FromPolygons([tuple(v) for v in sc], [tuple(p.vertices) for p in src.data.polygons])
pick = [p.index for p in me.polygons if cent[p.index, 2] > 0.8 and cap_bvh.find_nearest(Vector(cent[p.index]))[3] < 0.004]
nrm = np.array([v.normal[:] for v in me.vertices])
used = sorted({v for i in pick for v in me.polygons[i].vertices})
idx = {v: n for n, v in enumerate(used)}
print("UNDER scalp", len(pick), "faces")


def make_under():
    hm = bpy.data.meshes.new("Hair Under")
    P = basis[used] + nrm[used] * UNDER
    hm.from_pydata(P.tolist(), [], [[idx[v] for v in me.polygons[i].vertices] for i in pick])
    hm.materials.append(under_mat)
    for poly in hm.polygons:
        poly.use_smooth = True
    ob = bpy.data.objects.new("Hair Under", hm)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = body.parent
    ob.matrix_world = body.matrix_world
    ob.shape_key_add(name="Basis", from_mix=False)
    for k in kb[1:]:
        c = np.array([v.co[:] for v in k.data])[used] + nrm[used] * UNDER
        nk = ob.shape_key_add(name=k.name, from_mix=False)
        nk.slider_min = k.slider_min
        nk.data.foreach_set("co", c.ravel())
    ob.shape_key_add(name="hat", from_mix=False)
    for g in body.vertex_groups:
        ws = []
        for v in used:
            for ge in me.vertices[v].groups:
                if ge.group == g.index and ge.weight > 0:
                    ws.append((idx[v], ge.weight))
        if ws:
            ng = ob.vertex_groups.new(name=g.name)
            for i, w in ws:
                ng.add([i], w, "REPLACE")
    am = ob.modifiers.new("Armature", "ARMATURE")
    am.object = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    return ob


for ob in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Hair ")]:
    if ob.name == "Hair Buzz Cut" or "Hair Under" in [m.name for m in ob.data.materials if m]:
        print("UNDER already on", ob.name)
        continue
    cap = make_under()
    bpy.ops.object.select_all(action="DESELECT")
    cap.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    print("UNDER", ob.name, len(ob.data.vertices), "points")

# ---------------------------------------------------------------- 4. UVs for the texture clean-up
uv = me.uv_layers.active.data
tris = []
mats = []
zs = []
for p in me.polygons:
    loops = list(p.loop_indices)
    for j in range(1, len(loops) - 1):
        tris.append([uv[loops[0]].uv[:], uv[loops[j]].uv[:], uv[loops[j + 1]].uv[:]])
        mats.append(p.material_index)
        zs.append(cent[p.index, 2])
np.savez(OUT, tris=np.array(tris), mats=np.array(mats), z=np.array(zs), names=np.array([m.name for m in me.materials]))
for o in bpy.data.objects:
    if o.type == "MESH" and o.data.shape_keys:
        for k in o.data.shape_keys.key_blocks[1:]:
            k.value = 0.0
bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)
print("SAVED", bpy.data.filepath)
