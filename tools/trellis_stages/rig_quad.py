# Rig a four-legged character from a Pixal3D build (Rex, Nov 28 2026: Hayden chose to keep him on all four paws, as
# Sofi drew him). rig.py only knows two-legged kids, so this gives the shape the old Rex's skeleton (build_wolf.py's
# bones, names and axes, so the game's code for him keeps working) fitted to where its own paws, back, head and tail
# are, weights from a closed copy (Blender's automatic weights fail on the generator's lumpy mesh), parts by colour
# (named materials for the detail recipes), and idle, walk, run, skate, jump, fall and growl.
#   blender -b --python rig_quad.py -- <trellis.glb> <out dir> <character json> [height m, default 1.05]
# The json's "parts" are like trellis_character's: {"name", "rgb": [[r, g, b], ...], "z": [lo, hi] (share of height)}.
# Writes <out dir>/rigged.blend (rig "WolfRig", mesh "Wolf"), ready for remesh.py.
import bpy, sys, math, json
from pathlib import Path
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
GLB, OUT, CFG = a[0], Path(a[1]), json.loads(Path(a[2]).read_text(encoding="utf-8-sig"))
HEIGHT = float(a[3]) if len(a) > 3 else 1.05
MAIN = Path("C:/Users/hggru/Game_dev/Platformer 1/tools")
sys.path.insert(0, str(MAIN))
import char_kit as CK                      # noqa: E402
from char_kit import Pose, X, Y, Z         # noqa: E402

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
for o in list(bpy.data.objects):
    if o != ob:
        bpy.data.objects.remove(o, do_unlink=True)
ob.parent = None
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data


def verts():
    V = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", V)
    return V.reshape(-1, 3)


def place(M):
    me.transform(M)
    me.update()


# stand him up: feet on the ground, middle on the origin, as tall as HEIGHT, nose to -Y (the ears are his highest
# point, so his head is at whichever end they're on)
V = verts()
place(Matrix.Translation((-(V[:, 0].min() + V[:, 0].max()) / 2, -(V[:, 1].min() + V[:, 1].max()) / 2, -V[:, 2].min())))
V = verts()
place(Matrix.Scale(HEIGHT / V[:, 2].max(), 4))
if CFG.get("yaw"):
    # a front picture drawn from a little to the side builds a shape turned that way (Tuskwinter, Nov 29 2026): the
    # json's "yaw" (degrees) turns it to face straight down -Y
    place(Matrix.Rotation(math.radians(CFG["yaw"]), 4, "Z"))
    V = verts()
    place(Matrix.Translation((-(V[:, 0].min() + V[:, 0].max()) / 2, -(V[:, 1].min() + V[:, 1].max()) / 2, 0)))
V = verts()
if V[V[:, 2].argmax(), 1] > 0:
    place(Matrix.Rotation(math.pi, 4, "Z"))
V = verts()
H = V[:, 2].max()
L = V[:, 1].max() - V[:, 1].min()
print("QUAD size", round(H, 3), "tall", round(L, 3), "long", round(V[:, 0].max() * 2, 3), "wide")

# landmarks: the four skates near the ground, the back between them, the head in front, the tail behind
low = V[V[:, 2] < 0.12 * H]
mid_y = np.median(low[:, 1])
paws = {}
for front, name in ((True, "front"), (False, "back")):
    for sx, side in ((1, "L"), (-1, "R")):
        g = low[((low[:, 1] < mid_y) == front) & (np.sign(low[:, 0]) == sx)]
        paws[f"{name}.{side}"] = g.mean(0)
fx = (abs(paws["front.L"][0]) + abs(paws["front.R"][0])) / 2
hx = (abs(paws["back.L"][0]) + abs(paws["back.R"][0])) / 2
fy = (paws["front.L"][1] + paws["front.R"][1]) / 2
hy = (paws["back.L"][1] + paws["back.R"][1]) / 2
band = V[(np.abs(V[:, 0]) < 0.6 * min(fx, hx)) & (V[:, 1] > fy + 0.1 * (hy - fy)) & (V[:, 1] < hy - 0.1 * (hy - fy))
         & (V[:, 2] > 0.2 * H)]
zb, zt = np.percentile(band[:, 2], 3), np.percentile(band[:, 2], 97)
zc = (zb + zt) / 2
headv = V[(V[:, 1] < fy) & (V[:, 2] > zt)]
hc = headv.mean(0)
nose_y = V[(V[:, 2] > zc) & (V[:, 2] < hc[2] + 0.05 * H)][:, 1].min()
tailv = V[(V[:, 1] > hy) & (V[:, 2] > zc)]
ankle = 0.16 * H
my = (fy + hy) / 2
print("QUAD paws front", round(fy, 3), "back", round(hy, 3), "x", round(fx, 3), round(hx, 3), "belly", round(zb, 3),
      "back", round(zt, 3), "head", [round(c, 3) for c in hc], "nose", round(nose_y, 3), "tail pts", len(tailv))

# the old Rex's bones (build_wolf.py), put on these landmarks
neck_h = Vector((0, fy, zc + 0.4 * (zt - zc)))
neck_t = Vector((0, fy + 0.6 * (hc[1] - fy), zt + 0.6 * (hc[2] - zt)))
B = {
    "root": ((0, my, 0), (0, my, 0.2 * H), None),
    "hips": ((0, hy, zc), (0, my, zc), "root"),
    "chest": ((0, my, zc), (0, fy, zc + 0.03 * H), "hips"),
    "neck": (tuple(neck_h), tuple(neck_t), "chest"),
    "head": (tuple(neck_t), (0, nose_y + 0.04 * L, neck_t.z + 0.02 * H), "neck"),
}
if len(tailv) > 20:
    base = Vector((0, hy + 0.03 * L, zt - 0.05 * (zt - zc)))
    tip = Vector(tailv[np.linalg.norm(tailv - np.array(base), axis=1).argmax()])
    midp = Vector(tailv.mean(0))
    B["tail1"] = (tuple(base), tuple(midp), "hips")
    B["tail2"] = (tuple(midp), tuple(tip), "tail1")
for sx, side in ((1, "L"), (-1, "R")):
    x, xh = fx * sx, hx * sx
    B.update({
        f"upper_front.{side}": ((x, fy, zc), (x, fy - 0.01 * L, 0.5 * (zc + ankle)), "chest"),
        f"lower_front.{side}": ((x, fy - 0.01 * L, 0.5 * (zc + ankle)), (x, fy, ankle), f"upper_front.{side}"),
        f"paw_front.{side}": ((x, fy, ankle), (x, fy - 0.08 * L, ankle - 0.05 * H), f"lower_front.{side}"),
        f"thigh.{side}": ((xh, hy - 0.02 * L, zc), (xh, hy - 0.06 * L, 0.55 * (zc + ankle)), "hips"),
        f"shin.{side}": ((xh, hy - 0.06 * L, 0.55 * (zc + ankle)), (xh, hy + 0.02 * L, ankle), f"thigh.{side}"),
        f"paw_back.{side}": ((xh, hy + 0.02 * L, ankle), (xh, hy - 0.06 * L, ankle - 0.05 * H), f"shin.{side}"),
    })
rig = CK.build_rig("WolfRig", B)
ob.name = me.name = "Wolf"

# weights: automatic weights on a closed voxel copy, carried across to the real mesh
cp = ob.copy()
cp.data = me.copy()
bpy.context.collection.objects.link(cp)
bpy.ops.object.select_all(action="DESELECT")
cp.select_set(True)
bpy.context.view_layer.objects.active = cp
cp.data.remesh_voxel_size = 0.012
bpy.ops.object.voxel_remesh()
cp.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
print("QUAD auto weights groups", len(cp.vertex_groups))
for vg in cp.vertex_groups:
    ob.vertex_groups.new(name=vg.name)
dt = ob.modifiers.new("dt", "DATA_TRANSFER")
dt.object = cp
dt.use_vert_data = True
dt.data_types_verts = {"VGROUP_WEIGHTS"}
dt.vert_mapping = "POLYINTERP_NEAREST"
dt.layers_vgroup_select_src = "ALL"
dt.layers_vgroup_select_dst = "NAME"
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.modifier_apply(modifier="dt")
bpy.ops.object.vertex_group_normalize_all(lock_active=False)
bpy.data.objects.remove(cp, do_unlink=True)
ob.parent = rig
am = ob.modifiers.new("Armature", "ARMATURE")
am.object = rig

# parts by colour: each face takes the part whose colours are nearest its own (only parts allowed at its height)
mat0 = me.materials[0]
tn = next(n for n in mat0.node_tree.nodes if n.type == "TEX_IMAGE")
img = tn.image
W, Hh = img.size
px = np.empty(W * Hh * 4, np.float32)
img.pixels.foreach_get(px)
px = px.reshape(Hh, W, 4)[..., :3]
uv = me.uv_layers.active.data
parts = CFG["parts"]
mats = []
for p in parts:
    m = mat0.copy()
    m.name = p["name"]
    mats.append(m)
me.materials.clear()
for m in mats:
    me.materials.append(m)
cols = [np.array(p["rgb"], float) / 255.0 for p in parts]
counts = [0] * len(parts)
for f in me.polygons:
    u = sum((uv[i].uv for i in f.loop_indices), Vector((0, 0))) / f.loop_total
    c = px[min(Hh - 1, max(0, int(u.y * Hh))), min(W - 1, max(0, int(u.x * W)))]
    z = f.center.z / H
    best, bd = 0, 1e9
    for i, p in enumerate(parts):
        lo, hi = p.get("z", [-1, 2])
        if not lo <= z <= hi:
            continue
        d = np.min(np.linalg.norm(cols[i] - c, axis=1))
        if d < bd:
            best, bd = i, d
    # "below" in the json: everything under a height is that part, whatever its colour (Rex's skates, Nov 28: the
    # pictures left them a red, white and blue smear, so the colours sorted bits of boot into fur and wheels)
    for fb in CFG.get("below", []):
        if z < fb["z"]:
            best = next(i for i, p in enumerate(parts) if p["name"] == fb["name"])
            break
    f.material_index = best
    counts[best] += 1
print("QUAD parts", {p["name"]: n for p, n in zip(parts, counts)})


# animations (build_wolf.py's idle, skate and growl, and new walk, run, jump and fall)
def flat_paws(p):
    for side in ("L", "R"):
        p.set_abs(f"paw_front.{side}", Matrix.Identity(3))
        p.set_abs(f"paw_back.{side}", Matrix.Identity(3))


def tail(p, a1, a2, x=0.0):
    if "tail1" in B:
        p.rel("tail1", (X, x), (Z, a1))
        p.rel("tail2", (Z, a2))


def idle(t):
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    p.rel("chest", (X, 0.015 * s))
    p.rel("neck", (X, -0.02 * s))
    p.rel("head", (Z, 0.05 * math.sin(4 * math.pi * t)), (X, 0.02 * s))
    tail(p, 0.12 * s, 0.18 * math.sin(2 * math.pi * t - 0.7))
    flat_paws(p)
    return p


def walk(t):
    # a trot on his skates: diagonal pairs step together (front left with back right)
    ph = 2 * math.pi * t
    p = Pose(B)
    for side, k in (("L", 0.0), ("R", math.pi)):
        s = math.sin(ph + k)
        lift = max(0.0, math.cos(ph + k))
        p.rel(f"upper_front.{side}", (X, -0.35 * s))
        p.rel(f"lower_front.{side}", (X, 0.45 * lift))
        p.rel(f"thigh.{side}", (X, 0.35 * s))
        p.rel(f"shin.{side}", (X, -0.4 * max(0.0, -math.cos(ph + k))))
    p.rel("chest", (Z, 0.04 * math.sin(ph)))
    p.rel("head", (X, 0.04 * math.sin(2 * ph)))
    tail(p, 0.25 * math.sin(ph), 0.3 * math.sin(ph - 0.8))
    flat_paws(p)
    p.offset = Vector((0, 0, 0.012 * abs(math.sin(ph))))
    return p


def run(t):
    # a gallop: front paws together, then back paws together, body rocking
    ph = 2 * math.pi * t
    s, c = math.sin(ph), math.cos(ph)
    p = Pose(B)
    p.rel("hips", (X, 0.08 * s))
    p.rel("chest", (X, -0.12 * s))
    p.rel("neck", (X, 0.1 * c))
    for side, k in (("L", 0.0), ("R", 0.3)):
        p.rel(f"upper_front.{side}", (X, -0.6 * math.sin(ph + k)))
        p.rel(f"lower_front.{side}", (X, 0.5 * max(0.0, math.cos(ph + k))))
        p.rel(f"thigh.{side}", (X, 0.6 * math.sin(ph + k + 0.6)))
        p.rel(f"shin.{side}", (X, -0.5 * max(0.0, -math.cos(ph + k + 0.6))))
    tail(p, 0.1 * s, 0.2 * c, x=0.4)
    flat_paws(p)
    p.offset = Vector((0, 0, 0.035 * max(0.0, s)))
    return p


def skate(t):
    ph = 2 * math.pi * t
    s = math.sin(ph)
    p = Pose(B)
    p.rel("hips", (Y, 0.06 * s), (X, -0.04))
    p.rel("chest", (Z, -0.05 * s), (X, 0.05))
    p.rel("neck", (X, 0.18))
    p.rel("head", (X, -0.1), (Z, 0.03 * s))
    tail(p, 0.1 * s, 0.15 * s, x=0.45)
    for side, sx in (("L", 1), ("R", -1)):
        push = max(0.0, s * sx)
        p.rel(f"thigh.{side}", (X, 0.45 * push), (Y, -0.3 * push * sx))
        p.rel(f"shin.{side}", (X, -0.1 * push))
        p.rel(f"upper_front.{side}", (X, -0.12 + 0.08 * s * sx))
        p.rel(f"lower_front.{side}", (X, 0.1))
    flat_paws(p)
    p.offset = Vector((0.02 * s, 0, -0.01 * abs(s)))
    return p


def jump(t):
    # in the air: front paws reach forward, back paws push out behind, head up, tail up
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    p.rel("chest", (X, -0.12))
    p.rel("neck", (X, -0.15))
    p.rel("head", (X, 0.1))
    for side in ("L", "R"):
        p.rel(f"upper_front.{side}", (X, -0.7 - 0.05 * s))
        p.rel(f"lower_front.{side}", (X, 0.6))
        p.rel(f"thigh.{side}", (X, 0.7 + 0.05 * s))
        p.rel(f"shin.{side}", (X, -0.3))
    tail(p, 0.1 * s, 0.15 * s, x=0.6)
    return p


def fall(t):
    # a comedy bail: paws splayed out and scrambling, head up, tail spinning
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    p.rel("neck", (X, -0.25))
    p.rel("head", (X, 0.15), (Z, 0.15 * s))
    for side, sx in (("L", 1), ("R", -1)):
        p.rel(f"upper_front.{side}", (Y, 0.6 * sx), (X, -0.3 + 0.3 * s * sx))
        p.rel(f"lower_front.{side}", (X, 0.4))
        p.rel(f"thigh.{side}", (Y, 0.5 * sx), (X, 0.2 - 0.3 * s * sx))
        p.rel(f"shin.{side}", (X, -0.3))
    tail(p, 0.6 * s, 0.6 * math.sin(2 * math.pi * t - 1.0))
    return p


def growl(t):
    shiver = 0.02 * math.sin(12 * math.pi * t)
    p = Pose(B)
    p.rel("chest", (X, 0.10))
    p.rel("neck", (X, 0.35))
    p.rel("head", (X, -0.25 + shiver))
    tail(p, shiver, 0.0, x=0.15)
    for side in ("L", "R"):
        p.rel(f"upper_front.{side}", (X, 0.15))
        p.rel(f"lower_front.{side}", (X, -0.25))
        p.rel(f"thigh.{side}", (X, -0.1))
    flat_paws(p)
    p.offset = Vector((0, 0, -0.03))
    return p


for name, frames, fn in (("idle", 60, idle), ("walk", 30, walk), ("run", 20, run), ("skate", 36, skate),
                         ("jump", 24, jump), ("fall", 24, fall), ("growl", 30, growl)):
    CK.make_action(rig, name, frames, fn)
CK.rest_pose(rig)
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "rigged.blend"))
print("QUAD done", len(me.vertices), "verts", len(me.polygons), "faces,", len(B), "bones")
