# After rig: rebuild a generated character's surface as one clean skin, the way Nina's was done by hand on Nov 28 2026
# (Hayden: "in the gray 3d model its surfaces are splotchy and uneven"). The generator's mesh is lumpy and full of
# overlapping bits (thousands of non-manifold edges), which no in-place smoothing fixes, so:
#   1. voxel remesh a copy of the rest shape into one closed skin, decimate it to a game size and smooth it (Taubin,
#      so it doesn't shrink);
#   2. new UVs, and the old model's colours baked across onto them (selected to active);
#   3. each new face takes the material of the nearest old face (the game finds parts by material name), and the
#      vertex weights come across from the old mesh (nearest face, interpolated);
#   4. a "skate" and a "fall" action (the game's riders and bails use them; the AI rig only has idle, walk, run,
#      jump and wave), from char_kit poses like build_nina.py's;
#   5. baked detail with the main repo's char_detail.py recipes: a normal map and AO, added to the glb without
#      touching its colour texture (the "tint" would replace it).
# Run with Blender 5.3 (or 4.5):
#   blender -b <rigged.blend> --python remesh.py -- <out dir> <name> <recipes json> [faces, default 56000]
#       ['["Jeans", "Beanie"]': parts whose white-grey smears are painted over with the part's own colour]
#       ['["Glasses"]': parts painted one even colour all over]
# recipes json: {"Skin": "skin", "Hair": "hair", ...} (char_detail's recipe names; "flat" for parts left crisp).
# Writes <out dir>/rigged_remesh.blend, <out dir>/<name>.glb and <out dir>/<name>_tex.png.
import bpy, sys, os, json, math, time
import numpy as np
from pathlib import Path
from mathutils.bvhtree import BVHTree
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT, NAME, RECIPES = Path(a[0]), a[1], json.loads(Path(a[2]).read_text())
FACES = int(a[3]) if len(a) > 3 else 56000
MAIN = Path("C:/Users/hggru/Game_dev/Platformer 1/tools")
sys.path.insert(0, str(MAIN))
import char_detail as K          # noqa: E402
import char_kit as CK            # noqa: E402
from char_kit import Pose, X, Y, Z   # noqa: E402

t0 = time.time()
src = next(o for o in bpy.data.objects if o.type == "MESH")
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
rig.data.pose_position = "REST"
if rig.animation_data:
    rig.animation_data.action = None
src.name = "Old"


def lap_fn(m):
    n = len(m.vertices)
    E = np.empty(len(m.edges) * 2, np.int64)
    m.edges.foreach_get("vertices", E)
    E = E.reshape(-1, 2)
    ia = np.concatenate([E[:, 0], E[:, 1]])
    ib = np.concatenate([E[:, 1], E[:, 0]])
    deg = np.maximum(np.bincount(ia, minlength=n).astype(float), 1)
    return lambda V: np.stack([np.bincount(ia, V[ib, k], minlength=n) for k in range(3)], 1) / deg[:, None] - V


def taubin(m, iters):
    V = np.empty(len(m.vertices) * 3)
    m.vertices.foreach_get("co", V)
    V = V.reshape(-1, 3)
    lap = lap_fn(m)
    for _ in range(iters):
        V += 0.5 * lap(V)
        V += -0.53 * lap(V)
    m.vertices.foreach_set("co", V.ravel())
    m.update()


# 1. remesh, decimate, smooth
new = src.copy()
new.data = src.data.copy()
new.name = NAME
bpy.context.collection.objects.link(new)
for md in list(new.modifiers):
    new.modifiers.remove(md)
new.vertex_groups.clear()
bpy.ops.object.select_all(action="DESELECT")
new.select_set(True)
bpy.context.view_layer.objects.active = new
new.data.remesh_voxel_size = 0.0035
bpy.ops.object.voxel_remesh()
for target, iters in ((60000 * 1.75, 30), (FACES, 8)):
    md = new.modifiers.new("dec", "DECIMATE")
    md.ratio = min(1.0, target / len(new.data.polygons))
    bpy.ops.object.modifier_apply(modifier="dec")
    taubin(new.data, iters)
for p in new.data.polygons:
    p.use_smooth = True
print("REMESH", len(new.data.vertices), "verts", len(new.data.polygons), "faces", round(time.time() - t0), "s")

# 2. UVs
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.003)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, shape_method="CONCAVE", margin=0.002)
bpy.ops.object.mode_set(mode="OBJECT")
new.data.uv_layers[0].name = K.UV

# 3. materials by nearest old face, own copies so the old model's stay as they are for the bake
om = src.data
bvh = BVHTree.FromPolygons([v.co for v in om.vertices], [p.vertices for p in om.polygons])
omi = [p.material_index for p in om.polygons]
for p in new.data.polygons:
    loc, nrm, idx, dist = bvh.find_nearest(p.center)
    p.material_index = omi[idx]
img = bpy.data.images.new(NAME + "_tex", 4096, 4096, alpha=False)
for s in new.material_slots:
    c = s.material.copy()
    c.name = s.material.name + "_new"
    s.material = c
    nt = c.node_tree
    tn = next((n for n in nt.nodes if n.type == "TEX_IMAGE"), None)
    if tn is None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        nt.links.new(tn.outputs["Color"], b.inputs["Base Color"])
    tn.image = img
    nt.nodes.active = tn

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 4
bk = sc.render.bake
bk.use_selected_to_active = True
bk.cage_extrusion = 0.012
bk.max_ray_distance = 0.03
bk.margin = 8
bpy.ops.object.select_all(action="DESELECT")
src.select_set(True)
new.select_set(True)
bpy.context.view_layer.objects.active = new
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})


def part_mask(names):
    """Texels of the colour picture that the parts named lie on."""
    W, H = img.size
    uv = new.data.uv_layers.active.data
    want = {i for i, s in enumerate(new.material_slots) if s.material.name[:-4] in names}
    mask = np.zeros((H, W), bool)
    new.data.calc_loop_triangles()
    for tri in new.data.loop_triangles:
        if tri.material_index not in want:
            continue
        P = np.array([uv[l].uv[:] for l in tri.loops]) * [W, H]
        x0, y0 = np.maximum(np.floor(P.min(0)).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(P.max(0)).astype(int), [W - 1, H - 1])
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        p, q, r = P
        dd = (q[1] - r[1]) * (p[0] - r[0]) + (r[0] - q[0]) * (p[1] - r[1])
        if abs(dd) < 1e-9:
            continue
        l1 = ((q[1] - r[1]) * (xs - r[0]) + (r[0] - q[0]) * (ys - r[1])) / dd
        l2 = ((r[1] - p[1]) * (xs - r[0]) + (p[0] - r[0]) * (ys - r[1])) / dd
        mask[y0:y1 + 1, x0:x1 + 1] |= (l1 >= -.05) & (l2 >= -.05) & (1 - l1 - l2 >= -.05)
    return mask


def read_px():
    W, H = img.size
    px = np.empty(W * H * 4, np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(H, W, 4)


def clean_white(names):
    """Parts that should have no white in them (jeans, a beanie): white-grey smears there are spots no picture saw
    well, so they take the colour of the part round them, keeping their light and shade (Bruno's jeans, Nov 28)."""
    px = read_px()
    rgb = px[..., :3]
    mx, mn = rgb.max(2), rgb.min(2)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    mask = part_mask(names)

    def box(x, r):
        x = np.pad(x, r, mode="edge").astype(np.float64)
        c = np.vstack([np.zeros((1, x.shape[1])), x.cumsum(0)])
        x = c[2 * r + 1:] - c[:-2 * r - 1]
        c = np.hstack([np.zeros((x.shape[0], 1)), x.cumsum(1)])
        return (c[:, 2 * r + 1:] - c[:, :-2 * r - 1]) / ((2 * r + 1) ** 2)
    bad = mask & (sat < 0.3) & (mx > 0.45)
    # and, on dark clothes, pale-grey smears that aren't quite white (Dash's navy hoodie and grey socks, Nov 28):
    # anything more than 1.7 times as bright as the part's own middle colour and duller than it
    lum0 = rgb @ np.array([.2126, .7152, .0722])
    for n in names:
        pm = part_mask({n})
        if pm.sum() < 100:
            continue
        ml, ms = np.median(lum0[pm]), np.median(sat[pm])
        bad |= pm & (lum0 > 1.7 * ml) & (sat < max(0.15, 0.8 * ms))
    good = mask & ~bad
    gw = box(good.astype(float), 24)
    local = np.stack([box(rgb[..., k] * good, 24) for k in range(3)], -1) / np.maximum(gw[..., None], 1e-6)
    lum = rgb @ np.array([.2126, .7152, .0722])
    llum = local @ np.array([.2126, .7152, .0722])
    shade = np.clip(box(lum, 3) / np.maximum(llum, 1e-3), 0.8, 1.15)
    alpha = np.clip(box(bad.astype(float), 2) * 1.6, 0, 1) * mask * (gw > 0.02)
    rgb[:] = rgb * (1 - alpha[..., None]) + np.clip(local * shade[..., None], 0, 1) * alpha[..., None]
    img.pixels.foreach_set(px.ravel())
    img.update()
    print("CLEANED", int(bad.sum()), "white texels in", sorted(names))


def solid(names):
    """Parts that are one plain colour (Dash's sunglasses, Nov 28): the pictures' reflections and the generator's
    guesses left them speckly, so each is painted its own middle colour (the median of its texels), all over."""
    px = read_px()
    rgb = px[..., :3]
    for n in names:
        if n.startswith("~"):
            # "~Part": only the orange-brown blotches in it take its own colour, light and shade kept (Moss, Nov 30
            # 2026: his green fur had rusty patches from his bag and scarf; painting all of it one colour also
            # painted over his eyes and mouth, which the parts had counted as fur)
            mask = part_mask({n[1:]})
            if not mask.any():
                continue
            r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
            lum = rgb.mean(2)
            med = np.median(rgb[mask], 0)
            off = mask & (r > g * 1.12) & (r > b * 1.3) & (g >= b) & (lum > 0.12) & (lum < 0.42)   # not the pinks of a mouth or eyelids
            k = (lum[off] / max(float(med.mean()), 1e-4))[:, None]
            rgb[off] = np.clip(med[None, :] * k, 0, 1)
            print("EVENED", n[1:], int(off.sum()), "texels")
            continue
        mask = part_mask({n})
        if mask.any():
            med = np.median(rgb[mask], 0)
            rgb[mask] = med
            print("SOLID", n, [round(float(c), 3) for c in med])
    img.pixels.foreach_set(px.ravel())
    img.update()


def listed(s):
    """A part list given as json, or as the path of a .json file holding one (Windows shells split a list with a
    space in a name, like "Fur Dark")."""
    return json.loads(Path(s).read_text(encoding="utf-8-sig") if s.endswith(".json") else s)


CLEAN = listed(a[4]) if len(a) > 4 else []
if CLEAN:
    clean_white(set(CLEAN))
SOLID = listed(a[5]) if len(a) > 5 else []
if SOLID:
    solid(SOLID)
img.filepath_raw = str(OUT / (NAME + "_tex.png"))
img.file_format = "PNG"
img.save()
img.pack()
print("COLOURS baked", round(time.time() - t0), "s")

# weights: each new point takes them from the old points of its own part, nearest four blended by distance (Heather,
# Nov 29 2026: her hair hangs over her arm, so the nearest old surface to some arm points was hair, and the arm
# followed the hair bone and tore into a flat sheet when she raised it). A part with no old points of its own falls
# back to all of them.
from mathutils.kdtree import KDTree
for vg in src.vertex_groups:
    new.vertex_groups.new(name=vg.name)
src_names = {g.index: g.name for g in src.vertex_groups}
old_w = [{src_names[g.group]: g.weight for g in v.groups} for v in om.vertices]
old_mat = [None] * len(om.vertices)
for p in om.polygons:
    for vi in p.vertices:
        old_mat[vi] = p.material_index
trees = {}
for mi in set(m for m in old_mat if m is not None) | {None}:
    idx = [i for i, m in enumerate(old_mat) if mi is None or m == mi]
    kd = KDTree(len(idx))
    for i in idx:
        kd.insert(om.vertices[i].co, i)
    kd.balance()
    trees[mi] = (kd, len(idx))
nm_ = new.data
votes = [dict() for _ in nm_.vertices]
for p in nm_.polygons:
    for vi in p.vertices:
        votes[vi][p.material_index] = votes[vi].get(p.material_index, 0) + 1
groups_new = {g.name: g for g in new.vertex_groups}
for v in nm_.vertices:
    mi = max(votes[v.index], key=votes[v.index].get) if votes[v.index] else None
    kd, n_ = trees.get(mi) if trees.get(mi, (None, 0))[1] >= 4 else trees[None]
    acc = {}
    tot = 0.0
    for co_, i, d in kd.find_n(v.co, 4):
        k = 1.0 / (d + 1e-4) ** 2
        tot += k
        for b, w in old_w[i].items():
            acc[b] = acc.get(b, 0.0) + w * k
    for b, w in acc.items():
        if w / tot > 0.01:
            groups_new[b].add([v.index], w / tot, "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
new.select_set(True)
bpy.context.view_layer.objects.active = new
bpy.ops.object.vertex_group_normalize_all(lock_active=False)
am = new.modifiers.new("Armature", "ARMATURE")
am.object = rig

# the old model goes, its materials are replaced by the new ones under the same names
olds = [s.material for s in src.material_slots]
bpy.data.objects.remove(src, do_unlink=True)
for s in new.material_slots:
    base = s.material.name[:-4]
    if base in bpy.data.materials:
        bpy.data.materials.remove(bpy.data.materials[base])
    s.material.name = base
new.data.name = NAME

# 4. skate and fall
mw = rig.matrix_world
B = {b.name: (tuple(mw @ b.head_local), tuple(mw @ b.tail_local), b.parent.name if b.parent else None)
     for b in rig.data.bones}
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"


def skate(t):
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    for sd, sg in (("L", 1), ("R", -1)):
        p.rel(f"thigh.{sd}", (X, -0.4))
        p.rel(f"shin.{sd}", (X, 0.75))
        p.rel(f"foot.{sd}", (X, -0.35))
        p.rel(f"upper_arm.{sd}", (Y, sg * (0.35 + 0.08 * s)))
        p.rel(f"forearm.{sd}", (X, -0.3))
    p.rel("spine", (X, 0.14), (Y, 0.05 * s))
    p.rel("chest", (Y, 0.04 * s))
    p.rel("head", (Z, 1.0), (X, -0.08))
    p.offset = Vector((0, 0, -0.05 + 0.008 * s))
    return p


def fall(t):
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    p.rel("thigh.L", (X, -0.25 + 0.15 * s))
    p.rel("thigh.R", (X, -0.25 - 0.15 * s))
    p.rel("shin.L", (X, 0.45))
    p.rel("shin.R", (X, 0.45))
    p.rel("upper_arm.L", (Y, -1.0 + 0.15 * s))
    p.rel("upper_arm.R", (Y, 1.0 + 0.15 * s))
    p.rel("forearm.L", (X, -0.5 - 0.2 * s))
    p.rel("forearm.R", (X, -0.5 + 0.2 * s))
    p.rel("head", (X, 0.08))
    return p


# only for a two-legged rig: a four-legged one (Rex, from rig_quad.py) comes with its own skate and fall
# (and only the ones it hasn't got: Bramble's plant.py makes her own)
if "upper_arm.L" in rig.data.bones:
    for nm, frames, fn in (("skate", 40, skate), ("fall", 24, fall)):
        if nm not in bpy.data.actions:
            CK.make_action(rig, nm, frames, fn)
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "rigged_remesh.blend"))

# 5. export, then the detail bake (not saved into the .blend)
glb = OUT / (NAME + ".glb")
bpy.ops.object.select_all(action="DESELECT")
K.export_glb(glb)
sc.render.bake.use_selected_to_active = False
sc.render.bake.margin = 6
# fur flows the way hair does (build_friend_detail.py passes the old Rex's fur as his "hair")
hair = [m for m in new.data.materials if RECIPES.get(m.name) in ("hair", "fur")]
# build_friend_detail.py runs main() when loaded, so only its definitions are run here (recipes R and _spread)
code = (MAIN / "build_friend_detail.py").read_text(encoding="utf-8")
ns = {"__name__": "bfd", "__file__": str(MAIN / "build_friend_detail.py")}
exec(compile(code[:code.rindex("main()")], "build_friend_detail.py", "exec"), ns)
spread = ns["_spread"](new, [m.name for m in hair] or ["Skin"])
flat = []
for m in new.data.materials:
    r = RECIPES.get(m.name, "skin")
    if r == "flat":
        K.flat(m)
        flat.append(m.name)
    else:
        rec = ns["R"][r]
        K.dress(m, lambda N, rec=rec: rec(N, spread))
maps = K.bake(new, rig, size=2048, name=NAME, ao_distance=0.025)
tmp = OUT / "_detail"
pngs = {k: K.save_png(im, tmp / f"{NAME}_{k}.png") for k, im in maps.items()}
js, binc = K._read_glb(glb)
js.setdefault("samplers", []).append({"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071})
smp = len(js["samplers"]) - 1
tex = {}
for key in ("normal", "ao"):
    data = Path(pngs[key]).read_bytes()
    binc += b"\0" * (-len(binc) % 4)
    js["bufferViews"].append({"buffer": 0, "byteOffset": len(binc), "byteLength": len(data)})
    binc += data
    js["images"].append({"name": f"detail_{key}", "mimeType": "image/png", "bufferView": len(js["bufferViews"]) - 1})
    js["textures"].append({"sampler": smp, "source": len(js["images"]) - 1})
    tex[key] = len(js["textures"]) - 1
js["buffers"][0]["byteLength"] = len(binc)
for m in js["materials"]:
    if m.get("name") in flat:
        continue
    m["normalTexture"] = {"index": tex["normal"]}
    m["occlusionTexture"] = {"index": tex["ao"]}
K._write_glb(glb, js, binc)
print("DONE", glb, os.path.getsize(glb), "bytes,", len(new.data.polygons), "faces,", round(time.time() - t0), "s")
