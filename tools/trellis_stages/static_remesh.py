# A generated model that the game moves as a whole (no bones): the Gloop King squashes, wobbles and hops through his
# own "Visual" node, so he needs no rig, only a clean skin. Like remesh.py but without the rig: the Pixal3D model is
# turned to face -Y and stood on the ground, voxel-remeshed into one closed skin, decimated to a game size and
# smoothed, given new UVs and its own colours baked back onto them (4096), and split into named parts by
# colour (json "parts", like rig.py's), each part its own material (the game finds parts by name).
#   blender -b --python static_remesh.py -- <trellis.glb> <parts json> <out.glb> [faces, default 60000]
#       [turn degrees, default 180: Pixal3D models come in facing away] [height in metres, default 2.5]
# parts json: {"parts": [{"name": "Goo", "rgb": [[r, g, b], ...], "rough": 0.2, "metal": 0.0}, ...]}
import bpy, sys, json, math
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
SRC, CFG, OUT = a[0], json.load(open(a[1])), a[2]
FACES = int(a[3]) if len(a) > 3 else 60000
TURN = float(a[4]) if len(a) > 4 else 180.0
HEIGHT = float(a[5]) if len(a) > 5 else 2.5

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in bpy.context.scene.objects:
    o.select_set(o.type == "MESH")
bpy.context.view_layer.objects.active = ms[0]
for o in ms:
    mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
if len(ms) > 1:
    bpy.ops.object.join()
src = bpy.context.view_layer.objects.active
for o in [o for o in bpy.context.scene.objects if o.type != "MESH"]:
    bpy.data.objects.remove(o)
# only the colour texture comes along (a generator's metal/roughness map lands scrambled after the remesh)
for m in src.data.materials:
    if m and m.use_nodes:
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                for k in ("Metallic", "Roughness"):
                    for ln in list(n.inputs[k].links):
                        m.node_tree.links.remove(ln)
src.matrix_world = Matrix.Rotation(math.radians(TURN), 4, "Z") @ src.matrix_world
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
co = np.array([v.co[:] for v in src.data.vertices])
lo, hi = co.min(0), co.max(0)
k = HEIGHT / (hi[2] - lo[2])
src.matrix_world = Matrix.Scale(k, 4) @ Matrix.Translation(Vector((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])))
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# 1. one closed skin
new = src.copy(); new.data = src.data.copy(); new.name = "Body"
bpy.context.scene.collection.objects.link(new)
for m in list(new.modifiers):
    new.modifiers.remove(m)
bpy.ops.object.select_all(action="DESELECT"); new.select_set(True); bpy.context.view_layer.objects.active = new
new.data.remesh_voxel_size = 0.0035 * HEIGHT / 1.2
bpy.ops.object.voxel_remesh()
tri = new.modifiers.new("tri", "TRIANGULATE")               # so the face count below is the game's triangles
bpy.ops.object.modifier_apply(modifier=tri.name)
dec = new.modifiers.new("dec", "DECIMATE"); dec.ratio = min(1.0, FACES / max(len(new.data.polygons), 1))
bpy.ops.object.modifier_apply(modifier=dec.name)
sm = new.modifiers.new("taubin", "SMOOTH"); sm.factor = 0.5; sm.iterations = 6
bpy.ops.object.modifier_apply(modifier="taubin")
for m in list(new.modifiers):
    new.modifiers.remove(m)
bpy.ops.object.shade_smooth()
for uvl in list(new.data.uv_layers):
    new.data.uv_layers.remove(uvl)
new.data.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")

# 2. colours baked across
img = bpy.data.images.new("tex", 4096, 4096, alpha=False)
bake = bpy.data.materials.new("bake"); bake.use_nodes = True
tn = bake.node_tree.nodes.new("ShaderNodeTexImage"); tn.image = img; bake.node_tree.nodes.active = tn
new.data.materials.clear(); new.data.materials.append(bake)
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 4
bk = sc.render.bake
bk.use_selected_to_active = True; bk.cage_extrusion = 0.012 * HEIGHT / 1.2; bk.max_ray_distance = 0.03 * HEIGHT / 1.2
bk.margin = 8
bpy.ops.object.select_all(action="DESELECT"); src.select_set(True); new.select_set(True)
bpy.context.view_layer.objects.active = new
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
W, H = img.size
px = np.empty(W * H * 4, np.float32); img.pixels.foreach_get(px); px = px.reshape(H, W, 4)

# 3. parts by colour: each face takes the part whose colours are nearest its own (sampled at its middle)
parts = CFG["parts"]
cols = [np.array(p["rgb"], float) / 255.0 for p in parts]
uv = new.data.uv_layers.active.data
mats = []
for p in parts:
    m = bpy.data.materials.new(p["name"]); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img
    m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = p.get("rough", 0.5)
    b.inputs["Metallic"].default_value = p.get("metal", 0.0)
    mats.append(m)
new.data.materials.clear()
for m in mats:
    new.data.materials.append(m)
srgb = lambda c: np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.clip(c, 0, 1), 1 / 2.4) - 0.055)
counts = [0] * len(parts)
import colorsys


def by_hue(c):
    """A part can say where it sits by hue (degrees), saturation and value instead of by sample colours: a pale,
    washed-out texture keeps its hues (the Gloop King's green goo and gold drapes are both pale)."""
    h, s, v = colorsys.rgb_to_hsv(*[float(x) for x in c])
    h *= 360
    for i, p in enumerate(parts):
        r = p.get("hsv")
        if not r:
            continue
        hl, hh = r.get("hue", [0, 360]); sl = r.get("sat", [0, 1]); vl = r.get("val", [0, 1])
        inh = hl <= h <= hh if hl <= hh else (h >= hl or h <= hh)
        if inh and sl[0] <= s <= sl[1] and vl[0] <= v <= vl[1]:
            return i
    return None
for poly in new.data.polygons:
    u = np.mean([uv[l].uv[:] for l in poly.loop_indices], 0)
    x, y = min(int(u[0] * W), W - 1), min(int(u[1] * H), H - 1)
    c = srgb(px[y, x, :3])
    best = by_hue(c)
    if best is None:
        best = int(np.argmin([np.min(np.linalg.norm(cs - c, axis=1)) for cs in cols]))
    poly.material_index = best
    counts[best] += 1
print("PARTS", {p["name"]: n for p, n in zip(parts, counts)})
img.filepath_raw = OUT.replace(".glb", "_tex.png"); img.file_format = "PNG"; img.save(); img.pack()
bpy.data.objects.remove(src)
bpy.ops.object.select_all(action="DESELECT"); new.select_set(True); bpy.context.view_layer.objects.active = new
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_cameras=False,
                          export_lights=False)
print("STATIC done", OUT, len(new.data.polygons), "faces")
