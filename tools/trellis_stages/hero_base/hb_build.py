# hero_base master: crotch weights, face clean-up, slider shape keys, walk check, export. Blender 5.3, CPU only.
#   blender -b <boy rigged_remesh.blend> --python hb_build.py -- <out dir>
import bpy, sys, json, numpy as np
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import hb_lib as L
OUT = Path(sys.argv[sys.argv.index("--") + 1])
ob, rig = L.objs(); me = ob.data
ob.name = me.name = "hero_base"
n = len(me.vertices)
co = np.array([v.co[:] for v in me.vertices])
ia, ib, deg = L.neighbours(ob)
ARMG = ["upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]
armw = L.get_w(ob, ARMG); ARM = armw.sum(1) > 0.01
handw = L.get_w(ob, ["hand.L", "hand.R"]).sum(1)
headw = L.get_w(ob, ["head"])[:, 0]

# 1. crotch and inner thighs: the hips/thigh weights smoothed over 0.12..0.56 m (arms left alone)
G = ["root", "hips", "spine", "thigh.L", "thigh.R", "shin.L", "shin.R"]
W0 = L.get_w(ob, G); mask = (co[:, 2] > 0.12) & (co[:, 2] < 0.56) & ~ARM
W = L.smooth_field(W0, mask, ia, ib, deg, 400); W[mask] /= np.maximum(W[mask].sum(1, keepdims=True), 1e-6)
L.set_w(ob, G, W, mask)
from hb_legclean import clean          # each leg follows only itself below the crotch
clean(ob)


def taubin(P, m, iters, lam=0.5, mu=-0.53):
    P = P.copy()
    for _ in range(iters):
        for f in (lam, mu):
            s = np.stack([np.bincount(ia, P[ib, k], minlength=n) for k in range(3)], 1) / deg[:, None]
            P[m] += f * (s[m] - P[m])
    return P


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# 2. face: a plain smooth surface and a small soft button nose
HEADZ = 0.756
head = (co[:, 2] > HEADZ + 0.03) & (headw > 0.5)
yfront = float(np.percentile(co[head, 1], 2))
ymid = float(co[head, 1].mean())
cand = head & (np.abs(co[:, 0]) < 0.03) & (co[:, 2] > 0.8) & (co[:, 2] < 1.0)
tip = co[np.nonzero(cand)[0][np.argmin(co[cand, 1])]]
print("FACE front y", round(yfront, 3), "head mid y", round(ymid, 3), "nose tip", tip.round(3))


def relax(P, m, iters):
    """Plain Laplacian on the masked points only (the rest hold still): with many rounds the patch becomes the
    smoothest surface spanning its rim, so a bump inside it (the nose) is filled away."""
    P = P.copy()
    for _ in range(iters):
        s = np.stack([np.bincount(ia, P[ib, k], minlength=n) for k in range(3)], 1) / deg[:, None]
        P[m] = s[m]
    return P


d = np.linalg.norm(co - tip, axis=1)
Sm = relax(co, head & (d < 0.055), 600)                       # the face with no nose
Sl = relax(co, head & (co[:, 2] > 0.80) & (co[:, 2] < 0.97) & (np.abs(co[:, 0]) < 0.11) & (co[:, 1] < ymid - 0.03), 25)
Sj = relax(co, head & (co[:, 2] < 0.86) & (co[:, 1] < ymid + 0.02), 40)   # a softer jaw line
wn = (1 - sstep(0.022, 0.05, d)) * head
facez = sstep(0.79, 0.81, co[:, 2]) * (1 - sstep(0.97, 1.0, co[:, 2]))
wf = head * facez * (1 - sstep(0.09, 0.12, np.abs(co[:, 0]))) * sstep(0.0, -0.03, co[:, 1] - ymid)
P = co + (Sl - co) * (0.9 * wf)[:, None]
# the nose: the filled face plus a clean soft dome (a scaled-down copy of the generated nose came out lumpy)
NOSE_H, NOSE_R = 0.011, 0.026
tip0 = Sm[np.argmin(np.where(head & (np.abs(co[:, 0]) < 0.01) & (np.abs(co[:, 2] - tip[2]) < 0.01), Sm[:, 1], 9))]
dn = np.linalg.norm(Sm - tip0, axis=1)
dome = NOSE_H * np.clip(1 - (dn / NOSE_R) ** 2, 0, 1) ** 2 * head
# blend the crease where the filled patch meets the rest of the face
Sm = relax(np.where((dn < 0.055)[:, None] & head[:, None], Sm, P), head & (dn < 0.085), 20)
P = np.where((dn < 0.085)[:, None] & head[:, None], Sm, P)
P = P + np.outer(dome, [0, -1, 0])
P = relax(P, head & (dn < 0.03), 4)          # even out the dome over the uneven triangles
wn = (dome > 0).astype(float)
Sm = np.where((dn < 0.085)[:, None] & head[:, None], Sm, P)
# the faces round the nose, for repainting the old nose's light and shade out of the texture
_uv = me.uv_layers.active.data
PATCH = [[tuple(_uv[l].uv) for l in pg.loop_indices] for pg in me.polygons if dn[list(pg.vertices)].max() < 0.07 and head[list(pg.vertices)].all()]
RING = [[tuple(_uv[l].uv) for l in pg.loop_indices] for pg in me.polygons if 0.075 < dn[list(pg.vertices)].min() and dn[list(pg.vertices)].max() < 0.1 and head[list(pg.vertices)].all() and Sm[list(pg.vertices), 1].mean() < ymid - 0.03]
_near = [pg for pg in me.polygons if dn[list(pg.vertices)].min() < 0.1 and head[list(pg.vertices)].all()]
json.dump({'patch': PATCH, 'ring': RING,
           'polys': [[list(pg.vertices), [list(_uv[l].uv) for l in pg.loop_indices]] for pg in _near],
           'dn': {int(i): float(dn[i]) for pg in _near for i in pg.vertices}}, open(OUT / 'nose_patch_uv.json', 'w'))
print('PATCH faces', len(PATCH))
print("NOSE out of the face from", round(float(-(co - Sm)[wn > 0.9][:, 1].min()), 4), "to",
      round(float(-(P - Sm)[wn > 0.9][:, 1].min()), 4), "m")
for i, v in enumerate(me.vertices):
    v.co = P[i]
me.update()
co = P.copy()
nrm = np.array([v.normal[:] for v in me.vertices])

# 3. shape keys for the creator's sliders
ob.shape_key_add(name="Basis", from_mix=False)


def key(name, delta, lo=0.0):
    k = ob.shape_key_add(name=name, from_mix=False)
    k.slider_min = lo
    k.data.foreach_set("co", (co + delta).ravel())
    print("KEY", name, "max move", round(float(np.linalg.norm(delta, axis=1).max()), 4), "m, slider min", lo)


sx = np.sign(co[:, 0])
body = ~head & ~ARM & (headw < 0.5)
armall = np.clip(armw.sum(1), 0, 1)
# girl: shoulders a little narrower (the arms come in with them), hips a little wider, rounder cheeks, softer jaw
shoulder = body * sstep(0.60, 0.68, co[:, 2]) * (1 - sstep(0.74, 0.79, co[:, 2])) * np.clip(np.abs(co[:, 0]) / 0.12, 0, 1)
hips = body * np.exp(-((co[:, 2] - 0.36) / 0.075) ** 2) * np.clip(np.abs(co[:, 0]) / 0.12, 0, 1)
cz = tip[2] - 0.02
cheek = np.zeros(n)
for s_ in (-1, 1):
    c = np.array([s_ * 0.07, yfront + 0.035, cz])
    cheek = np.maximum(cheek, np.exp(-(np.linalg.norm(co - c, axis=1) / 0.035) ** 2))
cheek *= head
jaw = head * sstep(0.77, 0.79, co[:, 2]) * (1 - sstep(0.83, 0.86, co[:, 2])) * (co[:, 1] < ymid + 0.02)
dg = np.zeros((n, 3))
dg[:, 0] += -0.012 * sx * np.maximum(shoulder, armall)
dg[:, 0] += 0.012 * sx * hips
dg += nrm * (0.006 * cheek)[:, None]
dg += (Sj - co) * (0.5 * jaw)[:, None] + nrm * (0.003 * jaw)[:, None]
key("girl", dg)
# build: chubby at +1, slim at -1, along the surface normal (the torso most; hands, feet and head least)
up = sstep(0.22, 0.32, co[:, 2])
wb = np.where(body, 1.0 * up + 0.55 * (1 - up), 0.0)
wb = np.where(body & (co[:, 2] < 0.08), 0.15, wb)
wb = np.where(ARM, 0.45 * (1 - np.clip(handw, 0, 1)) + 0.1 * np.clip(handw, 0, 1), wb)
wb = np.where(head | (headw >= 0.5), 0.15 + 0.6 * cheek, wb)
wb = L.smooth_field(wb[:, None], np.ones(n, bool), ia, ib, deg, 10)[:, 0]
key("build", nrm * (0.014 * wb)[:, None], -1.0)
key("cheeks", nrm * (0.016 * cheek)[:, None], -1.0)
key("jaw", (Sj - co) * (0.8 * jaw)[:, None] + nrm * (0.005 * jaw)[:, None], -1.0)
key("nose", (co - Sm) * wn[:, None], -1.0)
cand = head & (np.abs(co[:, 0]) < 0.02) & (co[:, 2] < 0.82)
cc = co[np.nonzero(cand)[0][np.argmin(co[cand, 1])]] if cand.any() else np.array([0.0, yfront + 0.01, 0.785])
print("CHIN point", cc.round(3))
chin = head * np.exp(-(np.linalg.norm(co - cc, axis=1) / 0.03) ** 2)
key("chin", np.outer(chin, [0, -0.018, -0.006]), -1.0)
ob.active_shape_key_index = 0

# 4. walk check: each key at full (and -1 where it goes both ways), edge stretch through the walk against its own rest
E, ep = L.edge_parts(ob)
keys = ob.data.shape_keys.key_blocks


def setk(vals):
    for kb in keys[1:]:
        kb.value = vals.get(kb.name, 0.0)


act = bpy.data.actions["walk"]
fr = range(int(act.frame_range[0]), int(act.frame_range[1]) + 1, 3)
walk = {}
for label, vals in [("none", {}), ("girl", {"girl": 1}), ("build+1", {"build": 1}), ("build-1", {"build": -1}),
                    ("cheeks", {"cheeks": 1}), ("jaw", {"jaw": 1}), ("nose+1", {"nose": 1}), ("nose-1", {"nose": -1}),
                    ("chin+1", {"chin": 1}), ("chin-1", {"chin": -1}), ("girl+build", {"girl": 1, "build": 1})]:
    setk(vals)
    L.set_pose(rig, None)
    c0 = L.coords(ob)
    L0 = np.linalg.norm(c0[E[:, 0]] - c0[E[:, 1]], axis=1) + 1e-6
    rig.animation_data.action = act
    try:
        rig.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    worst = []
    for f in fr:
        bpy.context.scene.frame_set(f)
        c = L.coords(ob)
        Lf = np.linalg.norm(c[E[:, 0]] - c[E[:, 1]], axis=1) + 1e-6
        r = np.maximum(Lf / L0, L0 / Lf)
        worst.append((np.percentile(r, 95), r.max()))
    rig.animation_data.action = None
    walk[label] = [round(float(max(w[0] for w in worst)), 2), round(float(max(w[1] for w in worst)), 2)]
    print("WALK", label, walk[label])
setk({})
rep = L.posetest(ob, rig, "final")
json.dump({"posetest": rep, "walk": walk}, open(OUT / "posetest.json", "w"), indent=1)

# the texture with the specks painted out
img = max(bpy.data.images, key=lambda i: i.size[0])
img.unpack(method="REMOVE") if img.packed_file else None
img.filepath = str(OUT / "hero_base_tex.png")
img.reload()
img.pack()
img.name = "hero_base_tex"
L.set_pose(rig, None)
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "hero_base.blend"))
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=str(OUT / "hero_base.glb"), export_format="GLB", use_renderable=True,
                          export_apply=False, export_cameras=False, export_lights=False, export_yup=True,
                          export_animations=True, export_morph=True, export_morph_normal=True)
print("BONES", [b.name for b in rig.data.bones])
print("BUILD done")
