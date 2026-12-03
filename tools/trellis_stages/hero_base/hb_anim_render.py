# Frames of each clip for the animation contact sheet: Workbench (light on the graphics card), texture colours,
# three-quarter view, every 2nd frame.   blender -b <blend> --python hb_anim_render.py -- <out dir> <clips> [girl] [build]
import bpy, sys, math, os
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
OUT, CLIPS = a[0], a[1].split(",")
girl = float(a[2]) if len(a) > 2 else 0.0
build = float(a[3]) if len(a) > 3 else 0.0
sc = bpy.context.scene
ob = bpy.data.objects["hero_base"] if "hero_base" in bpy.data.objects else next(o for o in bpy.data.objects if o.type == "MESH")
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
kb = ob.data.shape_keys.key_blocks
# the face and hair parts to show (by object name); without a list every mesh shows
PARTS = set(a[4].split(",")) if len(a) > 4 and a[4] else None
for o in bpy.data.objects:
    if o.type == "MESH" and o is not ob:
        o.hide_render = PARTS is not None and o.name not in PARTS
        if o.data.shape_keys:
            for k in o.data.shape_keys.key_blocks[1:]:
                k.value = {"girl": girl, "build": build}.get(k.name, 0.0)
kb["girl"].value = girl
kb["build"].value = build
# Workbench shows a material with no texture in its viewport colour: give it the material's own base colour
for m in bpy.data.materials:
    if m.use_nodes:
        bs = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bs and not bs.inputs["Base Color"].links:
            m.diffuse_color = bs.inputs["Base Color"].default_value
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "TEXTURE"; sh.show_shadows = False; sh.show_cavity = False
sc.render.resolution_x = sc.render.resolution_y = 240
sc.render.film_transparent = False
w = sc.world or bpy.data.worlds.new("W"); sc.world = w
sh.background_type = "VIEWPORT"; sh.background_color = (0.96, 0.95, 0.92)
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.5
t = math.radians(35); tg = Vector((0, 0, 0.62))
cam.location = tg + Vector((6 * math.sin(t), -6 * math.cos(t), 1.0))
cam.rotation_euler = (tg - cam.location).to_track_quat("-Z", "Y").to_euler()
for tr in rig.animation_data.nla_tracks:
    tr.mute = True
for c in CLIPS:
    act = bpy.data.actions[c]
    rig.animation_data.action = act
    try:
        rig.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    f0, f1 = (int(round(x)) for x in act.frame_range)
    d = os.path.join(OUT, c); os.makedirs(d, exist_ok=True)
    for i, f in enumerate(range(f0, f1 + 1, 2)):
        sc.frame_set(f)
        sc.render.filepath = os.path.join(d, f"f{i:03d}.png")
        bpy.ops.render.render(write_still=True)
    print("FRAMES", c, f1 - f0 + 1)
