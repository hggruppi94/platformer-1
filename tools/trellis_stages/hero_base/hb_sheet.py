# hero_base slider sheet, Cycles on the CPU (the GPU belongs to the props thread), plus the re-export without the
# constant scale tracks.   blender -b hero_base.blend --python hb_sheet.py -- <out dir>
import bpy, sys, math
from pathlib import Path
from mathutils import Vector
OUT = Path(sys.argv[sys.argv.index("--") + 1])
SH = OUT / "sheet"; SH.mkdir(exist_ok=True)
ob = next(o for o in bpy.data.objects if o.type == "MESH")
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
keys = ob.data.shape_keys.key_blocks

# re-export: drop channels that never change (scale), so a bone-scale slider (legs) isn't reset every frame
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=str(OUT / "hero_base.glb"), export_format="GLB", use_renderable=True,
                          export_apply=False, export_cameras=False, export_lights=False, export_yup=True,
                          export_animations=True, export_morph=True, export_morph_normal=True,
                          export_optimize_animation_size=True, export_optimize_animation_keep_anim_armature=False)

sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24; sc.cycles.use_denoising = True
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
for o in [o for o in sc.objects if o.type in ("LIGHT", "CAMERA")]:
    bpy.data.objects.remove(o)
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"
for rot, e in (((50, 0, -35), 2.4), ((60, 0, 150), 1.0)):
    s = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN")); sc.collection.objects.link(s)
    s.data.energy = e; s.rotation_euler = [math.radians(r) for r in rot]
rig.animation_data.action = bpy.data.actions["idle"]
try:
    rig.animation_data.action_slot = bpy.data.actions["idle"].slots[0]
except Exception:
    pass
sc.frame_set(1)


def shot(name, ang, target, span, px=560):
    sc.render.resolution_x = sc.render.resolution_y = px
    cam.data.ortho_scale = span
    t = math.radians(ang)
    cam.location = target + Vector((6 * math.sin(t), -6 * math.cos(t), 0))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = str(SH / f"{name}.png")
    bpy.ops.render.render(write_still=True)


def setk(**v):
    for kb in keys[1:]:
        kb.value = v.get(kb.name, 0.0)
    bpy.context.view_layer.update()


BODY = Vector((0, 0, 0.54)); FACE = Vector((0, 0, 0.86))
setk(); shot("master_front", 0, BODY, 1.2); shot("master_three", 35, BODY, 1.2); shot("master_face", 0, FACE, 0.4)
setk(girl=1); shot("girl_front", 0, BODY, 1.2); shot("girl_three", 35, BODY, 1.2); shot("girl_face", 0, FACE, 0.4)
setk(build=1); shot("build_plus", 0, BODY, 1.2)
setk(build=-1); shot("build_minus", 0, BODY, 1.2)
for k in ("cheeks", "jaw", "nose", "chin"):
    setk(**{k: 1}); shot(f"{k}_plus", 0, FACE, 0.4)
    if k != "jaw":
        setk(**{k: -1}); shot(f"{k}_minus", 0, FACE, 0.4)
for k in ("nose", "chin"):
    setk(**{k: 1}); shot(f"{k}_plus_side", 90, FACE, 0.4)
    setk(**{k: -1}); shot(f"{k}_minus_side", 90, FACE, 0.4)
setk(); shot("master_face_side", 90, FACE, 0.4)
# legs: bone scale, not a shape key. thigh.L/R scaled 1.15 along their length; shin and foot inherit it, and the root
# goes up by the extra leg length so the feet stay on the floor
s = 1.15
for side in ("L", "R"):
    rig.pose.bones["thigh." + side].scale = (1, s, 1)
bpy.context.view_layer.update()
hip = rig.data.bones["thigh.L"].head_local.z
rig.location.z = hip * (s - 1)
shot("legs_long", 0, BODY + Vector((0, 0, 0.03)), 1.26)
print("SHEET done")
