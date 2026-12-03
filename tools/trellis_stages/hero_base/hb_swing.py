# Swing bones for long hair on hero_base's rig (Dec 3 2026): short chains under "head", one per long-hair family, for a
# spring in the game. Hairstyles are weighted onto them by hb_hair.py (its <chain> argument).
#   hair_tail_1..3      a ponytail, a braid, a side ponytail: from the top of the back of the head (where the pilot's
#                       ponytail is tied, (0, 0.07, 1.10)) down its curve to (0, 0.18, 0.74), measured on that ponytail
#   hair_twin_L/R_1..2  twin tails: from above each ear, out and down
#   hair_back_1..2      long hair and a bob: down the back of the head
#   blender -b <blend> --python hb_swing.py -- <out.blend>
import bpy, sys
from mathutils import Vector

CHAINS = {
    "hair_tail": [(0, 0.07, 1.10), (0, 0.16, 1.02), (0, 0.17, 0.90), (0, 0.18, 0.74)],
    "hair_twin_L": [(0.11, 0.03, 1.02), (0.16, 0.05, 0.93), (0.18, 0.06, 0.80)],
    "hair_twin_R": [(-0.11, 0.03, 1.02), (-0.16, 0.05, 0.93), (-0.18, 0.06, 0.80)],
    "hair_back": [(0, 0.14, 1.00), (0, 0.18, 0.90), (0, 0.17, 0.78)],
}

rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
bpy.context.view_layer.objects.active = rig
for o in bpy.context.selected_objects:
    o.select_set(False)
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones
for name, pts in CHAINS.items():
    parent = eb["head"]
    for i in range(len(pts) - 1):
        bn = f"{name}_{i + 1}"
        b = eb.get(bn) or eb.new(bn)
        b.head, b.tail = Vector(pts[i]), Vector(pts[i + 1])
        b.roll = 0.0
        b.parent = parent
        b.use_connect = i > 0
        b.use_deform = True
        parent = b
bpy.ops.object.mode_set(mode="OBJECT")
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
print("SWING bones", [b.name for b in rig.data.bones if b.name.startswith("hair_")])
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("--") + 1])
