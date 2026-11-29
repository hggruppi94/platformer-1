# Turn a rigged character round (degrees about the up axis) and keep it as its rest shape: the rig and its mesh are
# turned and the turn applied, so the bones, weights and actions stay right. For a model the rig stage left facing
# away (Bruno, Nov 28 2026: his eyes were found on the wrong side, so he came out backwards).
#   blender -b <rigged.blend> --python turn.py -- <out.blend> [degrees, default 180]
import bpy, sys, math

a = sys.argv[sys.argv.index("--") + 1:]
deg = float(a[1]) if len(a) > 1 else 180.0
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
rig.data.pose_position = "REST"
bpy.ops.object.select_all(action="DESELECT")
for o in bpy.data.objects:
    if o.type in ("ARMATURE", "MESH"):
        o.select_set(True)
bpy.context.view_layer.objects.active = rig
rig.rotation_euler.z += math.radians(deg)
bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
bpy.ops.wm.save_as_mainfile(filepath=a[0])
print("TURNED", deg, a[0])
