# Make a rigged character taller and slimmer without touching the head (Heather, Nov 29 2026, Hayden: "a little taller
# and skinnier"). Below the neck everything is stretched up (`tall`) and pulled in towards the middle (`slim`), easing
# to nothing over a few cm at the neck; the head just moves up with it. Bones are moved the same way, so the actions
# still fit. Run on rigged.blend before remesh.py.
#   blender -b <rigged.blend> --python reshape.py -- <out.blend> [tall, default 1.1] [slim, default 0.88]
import bpy, sys
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
TALL = float(a[1]) if len(a) > 1 else 1.1
SLIM = float(a[2]) if len(a) > 2 else 0.88
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig)
rig.data.pose_position = "REST"
NZ = (rig.matrix_world @ rig.data.bones["head"].head_local).z     # the neck
EASE = 0.05


def move(p):
    z = p.z
    k = min(1.0, max(0.0, (NZ + EASE - z) / EASE))                 # 1 below the neck, 0 a few cm above
    k = k * k * (3 - 2 * k)
    s = 1 + (SLIM - 1) * k
    nz = z * TALL if z <= NZ else z + NZ * (TALL - 1)
    return Vector((p.x * s, p.y * s, nz))


mw, mwi = ob.matrix_world, ob.matrix_world.inverted()
for v in ob.data.vertices:
    v.co = mwi @ move(mw @ v.co)
ob.data.update()
rw, rwi = rig.matrix_world, rig.matrix_world.inverted()
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for eb in rig.data.edit_bones:
    h, t = move(rw @ eb.head), move(rw @ eb.tail)
    eb.head, eb.tail = rwi @ h, rwi @ t
bpy.ops.object.mode_set(mode="OBJECT")
rig.data.pose_position = "POSE"
top = max((mw @ v.co).z for v in ob.data.vertices)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("RESHAPE tall", TALL, "slim", SLIM, "neck", round(NZ, 3), "now", round(top, 3), "m tall")
