# Renders a character glb in its rest pose from the front, three-quarter, side and back on a plain grey floor.
#   blender -b --python render_model.py -- <glb> <out prefix>
import bpy, math, sys
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
glb, out, hl = a[0], a[1], a[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
sc = bpy.context.scene
for o in sc.objects:
    if o.type == "ARMATURE":
        o.data.pose_position = "REST"
        if o.animation_data: o.animation_data.action = None
for m in bpy.data.materials:
    if m.name == hl and m.use_nodes:
        nt = m.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        for l in list(b.inputs["Base Color"].links): nt.links.remove(l)
        b.inputs["Base Color"].default_value = (1, 0, 0.8, 1); b.inputs["Emission Color"].default_value = (1, 0, 0.8, 1); b.inputs["Emission Strength"].default_value = 2
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
meshes = sorted([o for o in sc.objects if o.type == "MESH"], key=lambda o: len(o.data.vertices))
print("MESHES", [(o.name, len(o.data.vertices)) for o in meshes])
for o in meshes[-1:]:
    if True:
        e = o.evaluated_get(dg); m = e.to_mesh()
        for v in m.vertices:
            w = e.matrix_world @ v.co; lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
        e.to_mesh_clear()
ctr = (lo + hi) / 2; size = max(hi.z - lo.z, hi.x - lo.x)
sc.render.engine = "CYCLES"; sc.cycles.samples = 48; sc.cycles.use_denoising = True
try:
    p = bpy.context.preferences.addons["cycles"].preferences; p.compute_device_type = "OPTIX"; p.get_devices()
    for d in p.devices: d.use = True
    sc.cycles.device = "GPU"
except Exception: pass
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.76, 0.78, 1)
sun = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 3.0; sun.rotation_euler = (math.radians(40), 0, math.radians(-30))
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = size * 1.15
sc.render.resolution_x = sc.render.resolution_y = 400
for name, ang in (("front", 0), ("side", 90)):
    t = math.radians(ang); dist = size * 4
    cam.location = Vector((ctr.x + dist * math.sin(t), ctr.y - dist * math.cos(t), ctr.z + size * 0.08))
    cam.rotation_euler = (Vector((ctr.x, ctr.y, ctr.z)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = f"{out}_{name}.png"; bpy.ops.render.render(write_still=True)
print("RENDER done", round(hi.z - lo.z, 3), "m tall")
