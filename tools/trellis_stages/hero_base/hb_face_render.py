# Render faces put together from the face parts and sliders only (Cycles on the CPU).
#   blender -b hero_base_face.blend --python hb_face_render.py -- <out dir> <looks.json>
# looks.json: {"name": {"parts": ["Eyes Plain", ...], "keys": {"eye_size": 0.5, "smile": 1, "cheeks": 0.5, ...},
#                       "skin": [r, g, b] 0..255 (the tone wanted), "iris": [r, g, b] 0..1, "brow": [r, g, b] 0..1,
#                       "view": "front" | "three" | "side"}, ...}
import bpy, sys, json, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
OUT, LOOKS = a[0], json.load(open(a[1]))
sc = bpy.context.scene
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = bpy.data.objects["hero_base"]
FACE = [o for o in bpy.data.objects if o.type == "MESH" and o is not body]
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24; sc.cycles.use_denoising = True
sc.view_settings.view_transform = "Standard"
sc.view_settings.exposure = -0.6           # light skin tones blow out at full exposure
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"
for rot, e in (((50, 0, -35), 2.4), ((60, 0, 150), 1.0)):
    s = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN")); sc.collection.objects.link(s)
    s.data.energy = e; s.rotation_euler = [math.radians(r) for r in rot]
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.matrix_basis.identity()
# a tint over the skin texture, for trying skin tones
skin = bpy.data.materials["Skin"]
nt = skin.node_tree
bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
tex = bs.inputs["Base Color"].links[0].from_node
mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"
mix.inputs["Factor"].default_value = 1.0
nt.links.new(tex.outputs["Color"], mix.inputs["A"])
nt.links.new(mix.outputs["Result"], bs.inputs["Base Color"])


def colour(mat, rgb):
    b = next(n for n in bpy.data.materials[mat].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*rgb, 1)
    if b.inputs["Emission Strength"].default_value > 0:
        b.inputs["Emission Color"].default_value = (*rgb, 1)


base_iris = tuple(next(n for n in bpy.data.materials["Iris"].node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value[:3])
base_brow = tuple(next(n for n in bpy.data.materials["Brow"].node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value[:3])
SKIN0 = (172, 105, 72)        # the skin texture's middle tone round the face
for name, L in LOOKS.items():
    keys = L.get("keys", {})
    for o in [body] + FACE:
        o.hide_render = o is not body and o.name not in L.get("parts", [])
        if o.data.shape_keys:
            for kb in o.data.shape_keys.key_blocks[1:]:
                kb.value = keys.get(kb.name, 0.0)
    # "skin" is the tone wanted (sRGB 0..255); the texture's own middle tone is SKIN0, so the tint is their ratio in
    # linear light (it can go over 1, so light skin works as well as dark)
    lin = lambda c: ((c / 255 + 0.055) / 1.055) ** 2.4 if c / 255 > 0.04045 else c / 255 / 12.92
    tgt = L.get("skin")
    mix.inputs["B"].default_value = (*(lin(t) / lin(b) for t, b in zip(tgt, SKIN0)), 1) if tgt else (1, 1, 1, 1)
    colour("Iris", L.get("iris", base_iris))
    colour("Brow", L.get("brow", base_brow))
    bpy.context.view_layer.update()
    view = L.get("view", "front")
    ang = {"front": 0, "three": 35, "side": 90, "back": 180}[view]
    tg = Vector((0, 0, L.get("tz", 0.9)))
    sc.render.resolution_x = sc.render.resolution_y = L.get("px", 420)
    cam.data.ortho_scale = L.get("span", 0.3)
    t = math.radians(ang)
    cam.location = tg + Vector((6 * math.sin(t), -6 * math.cos(t), 0))
    cam.rotation_euler = (tg - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = f"{OUT}/{name}.png"
    bpy.ops.render.render(write_still=True)
    print("FACE render", name)
