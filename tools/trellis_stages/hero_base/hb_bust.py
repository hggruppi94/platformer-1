# The bald head and shoulders of hero_base, front, side and back, plain white, as the pictures Qwen draws a hairstyle
# onto (the hair pilot, Dec 3 2026). Side is seen from +X, so the hero faces left, as in the friends' pictures.
#   blender -b hero_base_face.blend --python hb_bust.py -- <out dir> [face parts, comma separated]
import bpy, sys, math, json
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
SHOW = set(a[1].split(",")) if len(a) > 1 and a[1] else set()
sc = bpy.context.scene
body = bpy.data.objects["hero_base"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.matrix_basis.identity()
for o in bpy.data.objects:
    if o.type == "MESH" and o is not body:
        o.hide_render = o.name not in SHOW
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 32; sc.cycles.use_denoising = True
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = SPAN = 0.62
for rot, e in (((50, 0, -35), 2.0), ((60, 0, 150), 0.8)):
    s = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN")); sc.collection.objects.link(s)
    s.data.energy = e; s.rotation_euler = [math.radians(r) for r in rot]
sc.render.resolution_x = sc.render.resolution_y = 1024
TG = Vector((0, 0.01, 0.9))
for name, d in (("front", Vector((0, -1, 0))), ("side", Vector((1, 0, 0))), ("back", Vector((0, 1, 0)))):
    cam.location = TG + d * 6
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = f"{OUT}/bald_{name}.png"
    bpy.ops.render.render(write_still=True)
json.dump({"target": list(TG), "span": SPAN, "px": 1024}, open(f"{OUT}/bust_camera.json", "w"))
print("BUST done")
