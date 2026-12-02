# A remade prop (Dec 1 2026: Hayden, "go through the asset catalog and redo everything with our new asset creation
# pipeline"). The Pixal3D model of a prop (best after project_views.py has painted it from its own pictures) is made
# into a drop-in replacement for the old baked prop: the same one mesh, with the old one's node and material name (the
# game finds props by those: scripts/detail_props.gd), fitted into exactly the old one's box (so its pivot, size and
# footprint match and every placement, MultiMesh and collision in the game still fits), one closed skin decimated to a
# triangle budget for how often it's drawn, new UVs, and its own colours, a normal map and soft shadows (AO) baked from
# the full-detail AI model onto it (the baked detail every new asset gets).
#   blender -b --python prop_remesh.py -- <painted.glb> <old.glb> <out.glb> <triangles> [yaw degrees, default 0]
#       [texture px, default 1024] [turn degrees, default 180: Pixal3D models come in facing away]
#       [voxel|direct, default voxel: direct skips the voxel remesh, for props made of thin shells]
# The old props were built facing Godot's +Z (Blender -Y); a Pixal3D model turned 180 faces the same way. "yaw" turns it
# on further for an old prop built side-on (the picket's rails run along Z).
import bpy, sys, math
import numpy as np
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OLD, OUT, FACES = a[0], a[1], a[2], int(a[3])
YAW = a[4] if len(a) > 4 else "0"
AUTO = YAW == "auto"
YAW = 0.0 if AUTO else float(YAW)
TEX = int(a[5]) if len(a) > 5 else 1024
TURN = float(a[6]) if len(a) > 6 else 180.0
MODE = a[7] if len(a) > 7 else "voxel"
# glow colours (Dec 1: Hayden, "I want this game to feel mystical"): the bright, strongly coloured pixels of these hues
# in the baked colour shine in the game (an emission map). Names from HUES, comma separated, or "none".
GLOW = [g for g in (a[8] if len(a) > 8 else "none").split(",") if g and g != "none"]
HUES = {"teal": (165, 200), "blue": (200, 235), "violet": (255, 290), "magenta": (295, 330), "pink": (325, 350),
        "amber": (22, 52), "gold": (40, 58), "lime": (65, 105), "red": (350, 12)}

bpy.ops.wm.read_factory_settings(use_empty=True)


def _import(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    ms = [o for o in new if o.type == "MESH"]
    for o in ms:
        mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ms[0]
    if len(ms) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    for o in new:
        if o != ob and o.name in bpy.data.objects:
            bpy.data.objects.remove(o)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return ob


old = _import(OLD)
OLD_NODE = old.name
OLD_MAT = old.data.materials[0].name if old.data.materials else "prop"
oc = np.array([v.co[:] for v in old.data.vertices])
olo, ohi = oc.min(0), oc.max(0)
print("OLD", OLD_NODE, OLD_MAT, olo.round(3), ohi.round(3), len(old.data.polygons))
bpy.data.objects.remove(old)

src = _import(SRC)
for m in src.data.materials:
    if m and m.use_nodes:
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                for k in ("Metallic", "Roughness"):
                    for ln in list(n.inputs[k].links):
                        m.node_tree.links.remove(ln)
src.matrix_world = Matrix.Rotation(math.radians(TURN + YAW), 4, "Z")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
co = np.array([v.co[:] for v in src.data.vertices])
lo, hi = co.min(0), co.max(0)
if AUTO:
    # "auto" (buildings): a quarter turn more when that makes the footprint's long side lie along the old one's, so it
    # isn't squashed into the old box the wrong way round (the croft in the pilot)
    ext, oext = hi - lo, ohi - olo
    if (ext[0] > ext[1]) != (oext[0] > oext[1]) and abs(ext[0] - ext[1]) > 0.08 * max(ext[0], ext[1]):
        src.matrix_world = Matrix.Rotation(math.radians(90), 4, "Z")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        co = np.array([v.co[:] for v in src.data.vertices])
        lo, hi = co.min(0), co.max(0)
        print("AUTO YAW turned 90")
# into the old box, axis by axis
k = (ohi - olo) / np.maximum(hi - lo, 1e-6)
src.matrix_world = Matrix.Translation(Vector(olo)) @ Matrix.Diagonal(Vector((k[0], k[1], k[2], 1.0))) @ \
    Matrix.Translation(Vector(-lo))
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
size = float((ohi - olo).max())

# 1. one closed skin at the budget
new = src.copy(); new.data = src.data.copy(); new.name = OLD_NODE; new.data.name = OLD_NODE
bpy.context.scene.collection.objects.link(new)
bpy.ops.object.select_all(action="DESELECT"); new.select_set(True); bpy.context.view_layer.objects.active = new
if MODE == "voxel":
    # voxels about as fine as the budget can keep: a skin far finer than the budget is torn apart when decimated
    new.data.remesh_voxel_size = size / min(360.0, max(70.0, 4.0 * math.sqrt(FACES)))
    bpy.ops.object.voxel_remesh()
    # drop little loose bits floating off the prop (a weathervane's tail, a stray stick by a stall): pieces under 2% of
    # the skin, which read as litter in the game
    import bmesh
    bm = bmesh.new(); bm.from_mesh(new.data)
    seen, parts = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, part = [v], []
        seen.add(v.index)
        while stack:
            u = stack.pop(); part.append(u)
            for e in u.link_edges:
                w2 = e.other_vert(u)
                if w2.index not in seen:
                    seen.add(w2.index); stack.append(w2)
        parts.append(part)
    total = len(bm.verts)
    drop = [u for p in parts if len(p) < 0.02 * total for u in p]
    if drop:
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        print("LOOSE dropped", len(drop), "of", total, "in", sum(1 for p in parts if len(p) < 0.02 * total), "bits")
    bm.to_mesh(new.data); bm.free()
else:
    # "direct": decimate the AI mesh as it is. A voxel remesh turns a mesh made of thin open shells (a strapped crate,
    # a bush of little leaves and roses) into a holey, lumpy skin; decimating it straight keeps its shape.
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=size / 2000.0)
    bpy.ops.object.mode_set(mode="OBJECT")
tri = new.modifiers.new("tri", "TRIANGULATE"); bpy.ops.object.modifier_apply(modifier=tri.name)
dec = new.modifiers.new("dec", "DECIMATE"); dec.ratio = min(1.0, FACES / max(len(new.data.polygons), 1))
bpy.ops.object.modifier_apply(modifier=dec.name)
sm = new.modifiers.new("taubin", "SMOOTH"); sm.factor = 0.4; sm.iterations = 3
bpy.ops.object.modifier_apply(modifier="taubin")
bpy.ops.object.shade_smooth()
for uvl in list(new.data.uv_layers):
    new.data.uv_layers.remove(uvl)
new.data.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.006)
bpy.ops.object.mode_set(mode="OBJECT")

# 2. colour, normal and AO baked from the full-detail model
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 8
bk = sc.render.bake
bk.use_selected_to_active = True; bk.cage_extrusion = size * 0.012; bk.max_ray_distance = size * 0.03; bk.margin = 8
holder = bpy.data.materials.new(OLD_MAT); holder.use_nodes = True
new.data.materials.clear(); new.data.materials.append(holder)
nt = holder.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")


def bake(kind, colour_space, **kw):
    img = bpy.data.images.new(OLD_NODE + "_" + kind.lower(), TEX, TEX, alpha=False)
    img.colorspace_settings.name = colour_space
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img
    nt.nodes.active = t
    bpy.ops.object.select_all(action="DESELECT"); src.select_set(True); new.select_set(True)
    bpy.context.view_layer.objects.active = new
    bpy.ops.object.bake(type=kind, **kw)
    return t


col = bake("DIFFUSE", "sRGB", pass_filter={"COLOR"})
nrm = bake("NORMAL", "Non-Color")
# AO on the new skin itself (no selected-to-active), so contact shadows come from its own shape
bk.use_selected_to_active = False
sc.cycles.samples = 32
img = bpy.data.images.new(OLD_NODE + "_ao", TEX, TEX, alpha=False); img.colorspace_settings.name = "Non-Color"
ao = nt.nodes.new("ShaderNodeTexImage"); ao.image = img; nt.nodes.active = ao
bpy.ops.object.select_all(action="DESELECT"); new.select_set(True); bpy.context.view_layer.objects.active = new
bpy.ops.object.bake(type="AO")
# soft AO into the colour (glTF's occlusion map needs an ORM; a gentle multiply reads the same in the game)
W = TEX
c = np.empty(W * W * 4, np.float32); col.image.pixels.foreach_get(c); c = c.reshape(-1, 4)
o = np.empty(W * W * 4, np.float32); ao.image.pixels.foreach_get(o); o = o.reshape(-1, 4)
c[:, :3] *= (0.8 + 0.2 * o[:, :1])  # gentle: the AI colours already carry their own shading
# the 3D build's colours come out duller than the picture it was made from: lift them back to its brightness
import os
FRONT = os.path.join(os.path.dirname(SRC), "front.png")
if os.path.exists(FRONT):
    fi = bpy.data.images.load(FRONT)
    fp = np.empty(fi.size[0] * fi.size[1] * fi.channels, np.float32); fi.pixels.foreach_get(fp)
    fp = fp.reshape(-1, fi.channels)[:, :3]
    bg = fp[0]
    obj = fp[np.abs(fp - bg).max(1) > 0.08]
    used = c[c[:, :3].sum(1) > 0.03, :3]
    if len(obj) and len(used):
        lift = float(np.clip(obj.mean() / max(used.mean(), 1e-4), 1.0, 1.4))
        c[:, :3] = np.clip(c[:, :3] * lift, 0, 1)
        print("LIFT", round(lift, 3))
col.image.pixels.foreach_set(c.ravel())
nt.nodes.remove(ao)
emi = None
if GLOW:
    rgb = c[:, :3]
    mx, mn = rgb.max(1), rgb.min(1)
    sat = (mx - mn) / np.maximum(mx, 1e-5)
    d = np.maximum(mx - mn, 1e-5)
    r, g, b = rgb[:, 0], rgb[:, 1], rgb[:, 2]
    hue = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    keep = np.zeros(len(rgb), bool)
    for name in GLOW:
        lo_h, hi_h = HUES[name]
        inh = (hue >= lo_h) & (hue <= hi_h) if lo_h < hi_h else (hue >= lo_h) | (hue <= hi_h)
        keep |= inh
    # soft ramp on brightness and saturation, so only the lit-up bits shine, not every surface of that colour
    k = np.clip((mx - 0.42) / 0.3, 0, 1) * np.clip((sat - 0.3) / 0.3, 0, 1) * keep
    e = np.zeros_like(c); e[:, :3] = rgb * k[:, None]; e[:, 3] = 1.0
    img = bpy.data.images.new(OLD_NODE + "_emission", TEX, TEX, alpha=False)
    img.pixels.foreach_set(e.ravel())
    emi = nt.nodes.new("ShaderNodeTexImage"); emi.image = img
    nt.links.new(emi.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.6
    print("GLOW", GLOW, "lit share", round(float((k > 0.1).mean()), 4))
nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
nm = nt.nodes.new("ShaderNodeNormalMap")
nt.links.new(nrm.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
bsdf.inputs["Roughness"].default_value = 0.7
for t in (col, nrm) + ((emi,) if emi else ()):
    t.image.filepath_raw = OUT.replace(".glb", "_" + t.image.name.split("_")[-1] + ".png"); t.image.file_format = "PNG"
    t.image.save(); t.image.pack()
bpy.data.objects.remove(src)
bpy.ops.object.select_all(action="DESELECT"); new.select_set(True); bpy.context.view_layer.objects.active = new
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_cameras=False,
                          export_lights=False, export_yup=True)
nc = np.array([v.co[:] for v in new.data.vertices])
print("PROP done", OUT, len(new.data.polygons), "tris box", nc.min(0).round(3), nc.max(0).round(3))
