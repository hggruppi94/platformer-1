# Hair pilot, step 2 (Dec 3 2026): the hair out of a Pixal3D model of hero_base's head wearing a hairstyle, fitted back
# onto hero_base's own scalp as a separate, recolourable mesh skinned to the head (and the "hair" bone for a ponytail).
#   blender -b <hero_base_face.blend or a hair blend> --python hb_hair.py -- <style dir> <object name> <out.blend>
#       [triangles, default 6000] [swing chain prefix(es), e.g. hair_tail, or -] [trim boxes, e.g. absx>0.07,y<0.06,z<0.87]
#       [voxel size, default 0.005] [smoothing rounds, default 6] [sheet thickness, default 0] [hair lift, default 0] [cap: all]
# <style dir> holds trellis.glb (Pixal3D on front/side/back from hair_pictures.py), front.png and side.png, drawn on
# hb_bust.py's renders: an orthographic camera 0.62 m across, centred on (0, 0.01, 0.9), 1024 px, side seen from +X.
#   1. Pixal3D's model, turned to face -y, sized and placed from the pictures' outlines, then fine-fitted to
#      hero_base's skin and tee (scale and move, a few rounds of nearest points; the hair left out of the fit).
#   2. The hair: hair-coloured points standing more than 2.5 mm off the skin, above the shoulders; the hair tie by its
#      red; small crumbs dropped.
#   3. Rebuilt as one closed skin (voxel remesh), cut to a game size, smoothed a little.
#   4. Fitted: nothing under the skin, the inner side pulled in to hug the scalp.
#   5. Skinned to the head (a ponytail's hanging part to the "hair" bone), the body's keys copied from the skin under
#      it, materials "Hair" (one plain colour, to recolour in the game) and "Hair Tie".
import bpy, bmesh, sys, math
import numpy as np
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

a = sys.argv[sys.argv.index("--") + 1:]
D, NAME, OUT = Path(a[0]), a[1], a[2]
FACES = int(a[3]) if len(a) > 3 else 6000
# the swing chain(s) the hair's hanging parts follow (hb_swing.py): a bone name prefix such as "hair_tail" (several
# prefixes with "+"), or "-" for none
CHAIN = a[4] if len(a) > 4 and a[4] not in ("-", "0", "") else ""


def parse_trim(spec):
    """hair to leave out, as boxes "absx>0.07,y<0.06,z<0.87" (several with ";")"""
    boxes = []
    for box in filter(None, spec.split(";")):
        conds = []
        for c in box.split(","):
            op = "<" if "<" in c else ">"
            ax, val = c.split(op)
            conds.append((ax.strip(), op, float(val)))
        boxes.append(conds)
    return boxes


# sunk under the skin before the cut (the pilot ponytail's front picture had long temple wisps its side and back didn't)
TRIM = parse_trim(a[5]) if len(a) > 5 else []
SPAN, TG, PX = 0.62, (0.0, 0.01, 0.9), 1024
K = SPAN / PX

# running a style again replaces it (an older one of the same name, or its ".001" copies, go first)
for o in [o for o in bpy.data.objects if o.name == NAME or o.name.startswith(NAME + ".")]:
    bpy.data.objects.remove(o)
body = bpy.data.objects["hero_base"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
me = body.data
basis = np.array([v.co[:] for v in me.vertices])
BODY_KEYS = [k.name for k in me.shape_keys.key_blocks[1:]]
kco = {k: np.array([v.co[:] for v in me.shape_keys.key_blocks[k].data]) for k in BODY_KEYS}
bvh = BVHTree.FromPolygons([tuple(v) for v in basis], [tuple(p.vertices) for p in me.polygons])


def signed(P):
    """distance over hero_base's skin (+ outside), the skin's normal and the face under each point"""
    d, n, f = np.empty(len(P)), np.empty((len(P), 3)), np.empty(len(P), int)
    for i, p in enumerate(P):
        loc, nrm, fi, dist = bvh.find_nearest(Vector(p))
        s = (Vector(p) - loc).dot(nrm)
        d[i], n[i], f[i] = math.copysign(dist, s), nrm[:], fi
    return d, n, f


# ---------------------------------------------------------------- 1. the Pixal3D model, in place
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=str(D / "trellis.glb"))
src = next(o for o in bpy.data.objects if o not in before and o.type == "MESH")
sm = src.data
C = np.empty(len(sm.vertices) * 3); sm.vertices.foreach_get("co", C); C = C.reshape(-1, 3)
Wm = np.array(src.matrix_world); C = C @ Wm[:3, :3].T + Wm[:3, 3]
C[:, 0] *= -1; C[:, 1] *= -1                                   # Pixal3D's models face away (yaw 180)
# each point's colour, from the base colour texture at its corners
img = next(n.image for n in src.material_slots[0].material.node_tree.nodes
           if n.type == "TEX_IMAGE" and n.outputs["Color"].links and n.outputs["Color"].links[0].to_socket.name == "Base Color")
W_, H_ = img.size
pix = np.empty(W_ * H_ * 4, np.float32); img.pixels.foreach_get(pix); pix = pix.reshape(H_, W_, 4)
uv = np.empty(len(sm.loops) * 2); sm.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
lv = np.empty(len(sm.loops), int); sm.loops.foreach_get("vertex_index", lv)
xi = np.clip((uv[:, 0] % 1) * W_, 0, W_ - 1).astype(int); yi = np.clip((uv[:, 1] % 1) * H_, 0, H_ - 1).astype(int)
lc = pix[yi, xi, :3]
col = np.zeros((len(sm.vertices), 3)); cnt = np.zeros(len(sm.vertices))
np.add.at(col, lv, lc); np.add.at(cnt, lv, 1); col /= np.maximum(cnt, 1)[:, None]
col = np.where(col <= 0.0031308, col * 12.92, 1.055 * np.power(np.clip(col, 0, 1), 1 / 2.4) - 0.055)   # to sRGB
V = col.max(1); S = (V - col.min(1)) / np.maximum(V, 1e-6)
# (the braid's tie is a deeper red than the pilot ponytail's: only 4 of its points passed r > 0.45, g < 0.25)
red = (col[:, 0] > 0.3) & (col[:, 0] > 2.2 * col[:, 1]) & (col[:, 0] > 1.8 * col[:, 2])
grey = S < 0.18
# hair against skin (measured on the pilot's two models: skin brightness 0.83 and blue/red 0.65, hair 0.52 and 0.22..0.54)
hairc = (V < 0.68) & (col[:, 2] < 0.62 * np.maximum(col[:, 0], 1e-3)) & ~grey & ~red


def outline(path):
    im = bpy.data.images.load(str(path))
    w, h = im.size
    p = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(p); p = p.reshape(h, w, 4)[::-1]   # top row first
    ink = (p[..., :3] < 0.94).any(-1)
    ys, xs = np.nonzero(ink)
    bpy.data.images.remove(im)
    return xs.min(), xs.max(), ys.min(), ys.max()


fx0, fx1, fy0, fy1 = outline(D / "front.png")
sx0, sx1, _, _ = outline(D / "side.png")
T0 = np.array([(fx0 - PX / 2) * K + TG[0], (sx0 - PX / 2) * K + TG[1], TG[2] - (fy1 - PX / 2) * K])
T1 = np.array([(fx1 - PX / 2) * K + TG[0], (sx1 - PX / 2) * K + TG[1], TG[2] - (fy0 - PX / 2) * K])
P0, P1 = C.min(0), C.max(0)
s = float(np.mean([(T1[i] - T0[i]) / (P1[i] - P0[i]) for i in (0, 2)]))
t = (T0 + T1) / 2 - s * (P0 + P1) / 2
X = C * s + t
print("HAIR start fit: scale", round(s, 4), "box", T0.round(3), T1.round(3))
# fine fit on the skin and tee (not the hair), with the frame's cut-off bottom left out
rng = np.random.default_rng(1)
pick = np.nonzero(~hairc & (X[:, 2] > 0.64))[0]
pick = rng.choice(pick, min(20000, len(pick)), replace=False)
for it in range(25):
    Pp = X[pick]
    Q = np.array([bvh.find_nearest(Vector(p))[0][:] for p in Pp])
    dd = np.linalg.norm(Pp - Q, axis=1)
    keep = dd < (0.05 if it < 5 else 0.015)
    pm, qm = Pp[keep].mean(0), Q[keep].mean(0)
    a_ = Pp[keep] - pm; b_ = Q[keep] - qm
    ds = float((a_ * b_).sum() / (a_ * a_).sum())
    X = (X - pm) * ds + qm
print("HAIR fine fit: last scale step", round(ds, 4), "median gap", round(float(np.median(dd[keep])) * 1000, 2), "mm on",
      int(keep.sum()), "points")

# ---------------------------------------------------------------- 2. the hair, as a solid
# Pixal3D's hair is one thin sheet (its outside), so cutting it out leaves a sheet that tears when rebuilt. Instead
# everything that isn't hair (face, ears, tee) is sunk 5 mm under hero_base's skin, the model is closed into a solid,
# and hero_base's head (lifted GAP off the skin) is taken away from it: what's left is only the hair, and its inside
# is hero_base's own scalp, so it hugs it exactly.
GAP, VOX = 0.0015, 0.003
d, n, f = signed(X)
print("HAIR check: hair-coloured", int(hairc.sum()), "of", len(X), "; red", int(red.sum()))
skinlike = ~(hairc | red)
for box in TRIM:
    m = np.ones(len(X), bool)
    for ax, op, val in box:
        v = np.abs(X[:, 0]) if ax == "absx" else X[:, "xyz".index(ax)]
        m &= (v < val) if op == "<" else (v > val)
    skinlike |= m
    print("HAIR trim", box, int(m.sum()), "points left out")
loc = X - n * d[:, None]                              # the nearest point on the skin
X2 = np.where(skinlike[:, None], loc - n * 0.005, X)
# slicked-down hair (space buns' smooth top) can sit closer to hero_base's skin than the cut takes away, and vanished,
# leaving a bald head: argument 10 lifts hair-coloured points to at least that far off the skin (metres, e.g. 0.006)
LIFT = float(a[9]) if len(a) > 9 and a[9] else 0.0
if LIFT > 0:
    low = (~skinlike) & (d < LIFT) & (d > -0.02) & (X[:, 2] > 0.86)
    X2 = np.where(low[:, None], loc + n * LIFT, X2)
    print("HAIR lifted", int(low.sum()), "hair points to", LIFT * 1000, "mm off the skin")
# shoulders and tee: in too, but not hair-coloured points (long hair lies on the back within 3 cm of the tee, and
# sinking it shredded long straight's back into lace)
X2 = np.where(((X2[:, 2] < 0.70) & (d < 0.03) & ~hairc)[:, None], loc - n * 0.005, X2)
sm.vertices.foreach_set("co", X2.ravel())
sm.update()
src.matrix_world.identity()
bpy.context.view_layer.objects.active = src
for o in bpy.context.selected_objects:
    o.select_set(False)
src.select_set(True)
# long hair hangs free of the body as one thin, deeply grooved sheet: thinner than the voxels in places, so it came
# out as lace. Argument 9 thickens the sheet inwards first (metres, e.g. 0.008; default 0, as the earlier styles were made)
THICK = float(a[8]) if len(a) > 8 and a[8] else 0.0
if THICK > 0:
    # copies of the sheet, stepped inwards along its normals 2 mm apart (closer than the voxels, so the voxel skin
    # below fuses them into one solid). Blender's Solidify and Decimate both crashed on Pixal3D's full model.
    bm0 = bmesh.new(); bm0.from_mesh(sm); bm0.verts.ensure_lookup_table()
    orig = list(bm0.verts); geom = orig + list(bm0.edges) + list(bm0.faces)
    # only the hair standing off the body: this model's darker skin reads as hair-coloured, and its copies poked out
    # through the face and the tee as specks
    off = (~skinlike) & (d > 0.004)
    nrm = [v.normal.copy() * float(off[i_]) for i_, v in enumerate(orig)]
    steps = max(1, math.ceil(THICK / 0.002))
    for k in range(1, steps + 1):
        vmap = bmesh.ops.duplicate(bm0, geom=geom)["vert_map"]
        for i_, v in enumerate(orig):
            vmap[v].co = v.co - nrm[i_] * (THICK * k / steps)
    bm0.to_mesh(sm); bm0.free(); sm.update()
    print("HAIR sheet thickened:", steps, "copies,", len(sm.polygons), "faces", flush=True)
rm = src.modifiers.new("Solid", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = VOX
bpy.ops.object.modifier_apply(modifier=rm.name)
# hero_base's skin lifted GAP along its normals, as the cutter
cut_me = me.copy()
cut = bpy.data.objects.new("cutter", cut_me); bpy.context.scene.collection.objects.link(cut)
if cut_me.shape_keys:
    cut.shape_key_clear()
cut_me.update()
nv = np.array([v.normal[:] for v in cut_me.vertices])
cut_me.vertices.foreach_set("co", (basis + nv * GAP).ravel())
cut_me.update()
bo = src.modifiers.new("Cut", "BOOLEAN"); bo.operation = "DIFFERENCE"; bo.object = cut
try:
    bo.solver = "MANIFOLD"
except TypeError:
    bo.solver = "EXACT"
bpy.ops.object.modifier_apply(modifier=bo.name)
bpy.data.objects.remove(cut)
# keep the pieces that are hair (most of their points near hair-coloured points of the model) and above the shoulders
from mathutils.kdtree import KDTree
kd = KDTree(len(X))
for i_, p_ in enumerate(X):
    kd.insert(Vector(p_), i_)
kd.balance()
rmesh = src.data
bm = bmesh.new(); bm.from_mesh(rmesh); bm.verts.ensure_lookup_table()
seen, pieces = set(), []
for v0 in bm.verts:
    if v0.index in seen:
        continue
    st, comp = [v0], []
    seen.add(v0.index)
    while st:
        v = st.pop(); comp.append(v)
        for e in v.link_edges:
            o = e.other_vert(v)
            if o.index not in seen:
                seen.add(o.index); st.append(o)
    pieces.append(comp)
drop, kept = [], 0
for comp in pieces:
    near = [kd.find(v.co)[1] for v in comp[::max(1, len(comp) // 400)]]
    share = float(np.mean([hairc[k] or red[k] for k in near]))
    zs = np.array([v.co.z for v in comp])
    if share < 0.6 or len(comp) < 200 or np.median(zs) < 0.72:
        drop += comp
    else:
        kept += 1
bmesh.ops.delete(bm, geom=drop, context="VERTS")
bm.to_mesh(rmesh); bm.free()
print("HAIR solid: kept", kept, "of", len(pieces), "pieces,", len(rmesh.polygons), "faces")
tie_pts = X[red]
ob = src
ob.name = NAME
ob.data.name = NAME
ob.data.materials.clear()

# ---------------------------------------------------------------- 3. a clean skin at a game size
# a closing pass: a 5 mm voxel skin fills small holes and slits (the pilot spikes' nape), then the fit below puts the
# inside back onto the scalp
# curly styles come out of Pixal3D pitted like a sponge (the curls are too small to keep): a bigger voxel and more
# smoothing make them one soft, bumpy mass instead (arguments 7 and 8)
VOXEL = float(a[6]) if len(a) > 6 and a[6] else 0.005
SMOOTH = int(a[7]) if len(a) > 7 and a[7] else 6
rm = ob.modifiers.new("Skin", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = VOXEL
bpy.ops.object.modifier_apply(modifier=rm.name)
cs = ob.modifiers.new("Smooth", "CORRECTIVE_SMOOTH"); cs.iterations = SMOOTH; cs.use_only_smooth = True
bpy.ops.object.modifier_apply(modifier=cs.name)
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.quads_convert_to_tris()
bpy.ops.object.mode_set(mode="OBJECT")
dm = ob.modifiers.new("Game", "DECIMATE"); dm.ratio = min(1.0, FACES / max(1, len(ob.data.polygons)))   # triangles
bpy.ops.object.modifier_apply(modifier=dm.name)
hm = ob.data
P = np.array([v.co[:] for v in hm.vertices])

# ---------------------------------------------------------------- 4. onto the scalp
HUG = 0.012
d, n, f = signed(P)
hm.update()
hn = np.array([v.normal[:] for v in hm.vertices])
inner = (hn * n).sum(1) < -0.3                       # the side of the hair that faces the head
dn = d.copy()
dn = np.where(inner & (d < HUG), GAP + np.maximum(d - GAP, 0) * 0.25, dn)
dn = np.maximum(dn, GAP)
P = P + n * (dn - d)[:, None]
for i, v in enumerate(hm.vertices):
    v.co = P[i]
print("HAIR fitted:", int((d < GAP).sum()), "points pushed out of the skin,", int((inner & (d < HUG)).sum()),
      "pulled in to hug the scalp,", len(hm.polygons), "faces")

# ---------------------------------------------------------------- 4b. a scalp cap under the gaps
# Qwen draws partings as dark lines and they're cut out as "not hair", leaving strips of bare scalp (twin tails' back
# parting, long straight's front parting and crown). hero_base's own scalp, in the hair colour, fills them: the head's
# skin that the hair covers (a ray out along its normal meets the hair within 2 cm: further, and a braid hanging behind the gap hid it;
# or the model's hair is painted on it there), closed over gaps up to about
# 2 x CLOSE rings of the skin wide, 1 mm under the hair's inside. Only the top and back of the head: never the face or
# the ears.
CLOSE = 9
hbvh = BVHTree.FromPolygons([tuple(p) for p in P], [tuple(p.vertices) for p in hm.polygons])
gi = body.vertex_groups["head"].index
headw = np.array([next((g.weight for g in v.groups if g.group == gi), 0.0) for v in me.vertices])
bn = np.array([v.normal[:] for v in me.vertices])
# (the forehead, whose skin faces forwards, only for narrow slots: closed as widely as the rest, the cap stuck out
# under the braid's ragged hairline as dark patches; and down the back to the nape, where its parting ran out)
front = bn[:, 1] <= -0.45
# (the sides above the ears too, for slicked-back hair, but not the ears: they stick out past 0.145 m, the skull doesn't)
cand = (headw > 0.5) & ((basis[:, 2] > 0.99) | ((basis[:, 1] > 0.05) & (basis[:, 2] > 0.82))
                        | (~front & (basis[:, 2] > 0.9) & (np.abs(basis[:, 0]) < 0.145)))
cov = np.zeros(len(basis), bool)
for i in np.nonzero(cand)[0]:
    hit = hbvh.ray_cast(Vector(basis[i] + bn[i] * 0.0005), Vector(bn[i]), 0.02)
    cov[i] = hit[0] is not None
# ...or Pixal3D's model has hair painted there, lying flat on the head: slicked-down hair (space buns' smooth top)
# hugs the scalp closer than the cut takes away, so it vanished and left a bald head; the cap is that hair now
PAINT = 0.02
for i in np.nonzero(cand & ~cov)[0]:
    _co, k_, dist_ = kd.find(Vector(basis[i]))
    cov[i] = dist_ < PAINT and bool(hairc[k_])
BE = np.array([e.vertices[:] for e in me.edges])


def grow(m, rings):
    m = m.copy()
    for _ in range(rings):
        g = m.copy(); g[BE[:, 0]] |= m[BE[:, 1]]; g[BE[:, 1]] |= m[BE[:, 0]]; m = g
    return m


# the forehead closes only narrow slots (2 rings): a front parting, not the ragged edge of a hairline
# argument 11 "all": the cap is the whole scalp (the candidates above), for a buzz cut: its hair is too short and
# patchy in Pixal3D's model to cut out or paint from
if len(a) > 10 and a[10] == "all":
    cov = cand.copy()
closed = np.where(front, ~grow(~grow(cov, 2), 2), ~grow(~grow(cov, CLOSE), CLOSE)) & cand
bare = closed & ~cov
# the whole scalp under the hair, not just the bare points: a slot narrower than the skin's own spacing (long braid's
# back parting) has no bare point in it at all. It's cut down to about CAP_TRIS triangles, which only sinks it a little
# (on a round head the coarser faces lie inside the finer ones).
CAP_TRIS = 1200
capf = [p for p in me.polygons if all(closed[j] for j in p.vertices)]
ncap = 0
if capf:
    vm = {}
    cv, cf = [], []
    for p in capf:
        for j in p.vertices:
            if j not in vm:
                vm[j] = len(cv); cv.append(tuple(basis[j] + bn[j] * GAP * 0.6))
        cf.append([vm[j] for j in p.vertices])
    cme = bpy.data.meshes.new("cap"); cme.from_pydata(cv, [], cf); cme.update()
    cob = bpy.data.objects.new("cap", cme); bpy.context.scene.collection.objects.link(cob)
    tris = sum(len(p.vertices) - 2 for p in cme.polygons)
    cd = cob.modifiers.new("Less", "DECIMATE"); cd.ratio = min(1.0, CAP_TRIS / max(1, tris))
    cme2 = cob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh().copy()
    bmh = bmesh.new(); bmh.from_mesh(hm); n0 = len(bmh.verts)
    bmh.from_mesh(cme2)                                  # appends the cap's verts and faces after the hair's
    bmesh.ops.triangulate(bmh, faces=[f_ for f_ in bmh.faces if len(f_.verts) > 3])
    bmh.to_mesh(hm); bmh.free(); hm.update()
    ncap = len(hm.vertices) - n0
    bpy.data.objects.remove(cob); bpy.data.meshes.remove(cme); bpy.data.meshes.remove(cme2)
P = np.array([v.co[:] for v in hm.vertices])
iscap = np.zeros(len(P), bool); iscap[len(P) - ncap:] = True
print("HAIR scalp cap:", int(bare.sum()), "bare scalp points;", ncap, "cap points under the hair")

# ---------------------------------------------------------------- 5. materials, bones, keys
for nm, rgb, rough in (("Hair", (0.11, 0.05, 0.025), 0.55), ("Hair Tie", (0.85, 0.08, 0.12), 0.5)):
    m = bpy.data.materials.get(nm) or bpy.data.materials.new(nm)
    m.use_nodes = True
    bs = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = (*rgb, 1); bs.inputs["Roughness"].default_value = rough
    hm.materials.append(m)
tie_pts = tie_pts[:: max(1, len(tie_pts) // 20000)]
# a real tie: the style asked Qwen for one (the faux-hawk's reddish tips came out as tie-red specks) and there are
# plenty of red points (the ponytail's had 6,679; a few stray reddish ones aren't one)
ASKED_TIE = "hair tie" in ((D / "prompts.json").read_text(encoding="utf-8") if (D / "prompts.json").exists() else "")
if ASKED_TIE and red.sum() > 1000:
    from mathutils.kdtree import KDTree
    kd = KDTree(len(tie_pts))
    for i, p in enumerate(tie_pts):
        kd.insert(Vector(p), i)
    kd.balance()
    nt = 0
    # a tie stands off the head (the hairline's reddish skin edge isn't one)
    dt, _, _ = signed(np.array([p.center[:] for p in hm.polygons]))
    for poly in hm.polygons:
        if kd.find(poly.center)[2] < 0.004 and dt[poly.index] > 0.015:
            poly.material_index = 1; nt += 1
    print("HAIR tie faces", nt)
for poly in hm.polygons:
    poly.use_smooth = True
d, n, f = signed(P)
ob.vertex_groups.clear()          # the boolean brings the cutter's (hero_base's) groups along; start clean
gh = ob.vertex_groups.new(name="head")
# hanging hair spreads along its chain by how far down the chain it hangs: each point is placed along the nearest
# chain (u = 0 at the chain's root, 1 per bone) and shared between the two bones whose middles it lies between, so the
# whole length moves, falling off smoothly bone to bone. Near the root it blends into the head; hair lying flat on the
# head (above the neck, within 2 to 4 cm of the scalp) stays on the head; hair more than 10-16 cm off the chain too.
# (Before: the nearest bone only, weighted by how far the hair stood off the skin, so long hair lying on the back stayed
# on the head and the braid's first two bones got nothing.)
def smooth01(x, a0, a1):
    t_ = np.clip((x - a0) / (a1 - a0), 0, 1)
    return t_ * t_ * (3 - 2 * t_)


chains = [sorted([b for b in rig.data.bones if b.name.startswith(c + "_")], key=lambda b: b.name)
          for c in CHAIN.split("+")] if CHAIN else []
bones = [b for ch in chains for b in ch]
W = np.zeros((len(P), 1 + len(bones)))
W[:, 0] = 1.0
if bones:
    off = 0
    best = np.full(len(P), 9.0); U = np.zeros(len(P)); CI = np.zeros(len(P), int)
    for ci, ch in enumerate(chains):
        H = np.array([b.head_local[:] for b in ch]); Tl = np.array([b.tail_local[:] for b in ch])
        seg = Tl - H; L2 = (seg * seg).sum(1)
        top = np.ones(len(ch)); top[-1] = 6.0          # the last bone runs on past its tail, for hair hanging lower
        for i, p in enumerate(P):
            t_ = np.clip(((p - H) * seg).sum(1) / L2, 0, top)
            dist = np.linalg.norm(H + seg * t_[:, None] - p, axis=1)
            k = int(np.argmin(dist))
            if dist[k] < best[i]:
                best[i], U[i], CI[i] = dist[k], k + t_[k], ci
    g = (1 - smooth01(best, 0.10, 0.16)) * np.where(P[:, 2] > 0.86, smooth01(d, 0.02, 0.04), 1.0)
    g[iscap] = 0.0
    starts = np.cumsum([0] + [len(ch) for ch in chains])
    # the chains were measured on the pilot ponytail: a braid or long hair hangs past their ends, which put nearly all
    # of it on the last bone. So the hair's own hanging length is stretched over the whole chain instead.
    U2 = U.copy()
    for ci, ch in enumerate(chains):
        m = (CI == ci) & (g > 0.05)
        if m.sum() > 20:
            lo_, hi_ = np.percentile(U[m], 2), np.percentile(U[m], 98)
            # thick hair on the crown sits apart from the hanging part along the chain (the braid: a cluster at
            # U < 0.5 high on the head, then nothing until the braid at 1.5): it stays on the head, and the chain is
            # spread over the hanging part only
            su = np.sort(U[m]); gaps = np.diff(su); k_ = int(np.argmax(gaps))
            if gaps[k_] > 0.25 and su[k_] < np.median(su):
                lo_ = su[k_ + 1]
                g[(CI == ci) & (U < lo_)] = 0.0
            U2[CI == ci] = (U[CI == ci] - lo_) / max(hi_ - lo_, 1e-3) * len(ch)
    wc = g * smooth01(U2, 0.0, 0.6)           # the root of the hanging part blends into the head
    for i in range(len(P)):
        nb = len(chains[CI[i]])
        uu = min(max(U2[i] - 0.5, 0.0), nb - 1.0)
        k0 = min(int(uu), nb - 1); fr = uu - k0
        W[i, 0] = 1 - wc[i]
        W[i, 1 + starts[CI[i]] + k0] += wc[i] * (1 - fr)
        if k0 + 1 < nb:
            W[i, 1 + starts[CI[i]] + k0 + 1] += wc[i] * fr
    E = np.array([e.vertices[:] for e in hm.edges]); ia = np.concatenate([E[:, 0], E[:, 1]]); ib = np.concatenate([E[:, 1], E[:, 0]])
    deg = np.maximum(np.bincount(ia, minlength=len(P)), 1)[:, None]
    for _ in range(4):
        W = np.stack([np.bincount(ia, W[ib, j], minlength=len(P)) for j in range(W.shape[1])], 1) / deg * 0.5 + W * 0.5
    W[iscap] = 0.0; W[iscap, 0] = 1.0
    W /= W.sum(1, keepdims=True)
gb = [gh] + [ob.vertex_groups.new(name=b.name) for b in bones]
for i in range(len(P)):
    for j, g in enumerate(gb):
        if W[i, j] > 1e-3:
            g.add([i], float(W[i, j]), "REPLACE")
if bones:
    print("HAIR swing", {b.name: int((W[:, 1 + j] > 0.25).sum()) for j, b in enumerate(bones)}, "points over 0.25 on each")
ob.parent = rig
am = ob.modifiers.new("Armature", "ARMATURE"); am.object = rig
ob.shape_key_add(name="Basis", from_mix=False)
for k in BODY_KEYS:
    dk = []
    for i, p in enumerate(P):
        poly = me.polygons[f[i]]
        vs = list(poly.vertices)
        loc = bvh.find_nearest(Vector(p))[0]
        wts = poly_3d_calc([Vector(basis[j]) for j in vs], loc)
        dk.append(sum(w * (kco[k][j] - basis[j]) for j, w in zip(vs, wts)))
    kb = ob.shape_key_add(name=k, from_mix=False)
    kb.slider_min = me.shape_keys.key_blocks[k].slider_min
    kb.data.foreach_set("co", (P + np.array(dk)).ravel())
    kb.value = 0.0
print("HAIR done", NAME, len(hm.polygons), "triangles, chain", CHAIN or "-")
bpy.ops.wm.save_as_mainfile(filepath=OUT)
