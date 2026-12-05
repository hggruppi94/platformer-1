# A furry Pixal3D model (moth kid A, Dec 5 2026) as one smooth closed skin before its colours are painted on: its fur
# came out as thousands of spikes, and paint on spikes shatters into slivers. Voxel remesh into one skin, smooth it,
# new UVs, and the generator's own paint baked across from the furry original (for spots no picture sees).
#   blender -b --python solid_skin.py -- <raw.glb> <out.glb> [voxel size, share of height, default 0.006] [smooth its, 20]
import bpy, sys
a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
vox = float(a[2]) if len(a) > 2 else 0.006
its = int(a[3]) if len(a) > 3 else 20
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in ms: o.select_set(True)
bpy.context.view_layer.objects.active = ms[0]
if len(ms) > 1: bpy.ops.object.join()
old = bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
H = old.dimensions.z
new = old.copy(); new.data = old.data.copy(); bpy.context.scene.collection.objects.link(new)
bpy.ops.object.select_all(action="DESELECT"); new.select_set(True); bpy.context.view_layer.objects.active = new
rm = new.modifiers.new("R", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = vox * H; rm.use_smooth_shade = True
bpy.ops.object.modifier_apply(modifier="R")
sm = new.modifiers.new("S", "SMOOTH"); sm.factor = 1.0; sm.iterations = its
bpy.ops.object.modifier_apply(modifier="S")
if len(new.data.polygons) > 120000:
    dm = new.modifiers.new("D", "DECIMATE"); dm.ratio = 120000 / len(new.data.polygons)
    bpy.ops.object.modifier_apply(modifier="D")
for l in list(new.data.uv_layers): new.data.uv_layers.remove(l)
new.data.uv_layers.new(name="UV")
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.003)
bpy.ops.object.mode_set(mode="OBJECT")
# the generator's paint, baked from the furry original onto the skin
img = bpy.data.images.new("skin_paint", 2048, 2048)
mat = bpy.data.materials.new("Skin"); mat.use_nodes = True
nt = mat.node_tree; tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
new.data.materials.clear(); new.data.materials.append(mat)
for n in nt.nodes: n.select = False
tex.select = True; nt.nodes.active = tex
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 1
try:
    sc.cycles.device = "GPU"
except Exception: pass
sc.render.bake.use_pass_direct = False; sc.render.bake.use_pass_indirect = False
sc.render.bake.use_selected_to_active = True; sc.render.bake.cage_extrusion = 0.03 * H; sc.render.bake.margin = 8
bpy.ops.object.select_all(action="DESELECT"); old.select_set(True); new.select_set(True); bpy.context.view_layer.objects.active = new
bpy.ops.object.bake(type="DIFFUSE")
nt.links.new(tex.outputs[0], bsdf.inputs["Base Color"])
img.pack()
bpy.data.objects.remove(old)
bpy.ops.object.select_all(action="DESELECT"); new.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format="GLB")
print("SKIN done", len(new.data.polygons), "faces", out)
