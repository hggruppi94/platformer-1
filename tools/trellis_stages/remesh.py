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
img.filepath_raw = str(OUT / (NAME + "_tex.png"))
img.file_format = "PNG"
img.save()
img.pack()
print("COLOURS baked", round(time.time() - t0), "s")

# weights
for vg in src.vertex_groups:
    new.vertex_groups.new(name=vg.name)
dt = new.modifiers.new("dt", "DATA_TRANSFER")
dt.object = src
dt.use_vert_data = True
dt.data_types_verts = {"VGROUP_WEIGHTS"}
dt.vert_mapping = "POLYINTERP_NEAREST"
dt.layers_vgroup_select_src = "ALL"
dt.layers_vgroup_select_dst = "NAME"
bpy.ops.object.select_all(action="DESELECT")
new.select_set(True)
bpy.context.view_layer.objects.active = new
bpy.ops.object.modifier_apply(modifier="dt")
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


for nm in ("skate", "fall"):
    if nm in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[nm])
CK.make_action(rig, "skate", 40, skate)
CK.make_action(rig, "fall", 24, fall)
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "rigged_remesh.blend"))

# 5. export, then the detail bake (not saved into the .blend)
glb = OUT / (NAME + ".glb")
bpy.ops.object.select_all(action="DESELECT")
K.export_glb(glb)
sc.render.bake.use_selected_to_active = False
sc.render.bake.margin = 6
hair = [m for m in new.data.materials if RECIPES.get(m.name) == "hair"]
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
