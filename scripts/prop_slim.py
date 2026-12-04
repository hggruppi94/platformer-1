# A Pixal3D prop made game-sized: joined, standing on the ground, facing the camera, decimated (UVs and texture kept),
# one material named after the prop, exported as a glb.
#   blender -b --python prop_slim.py -- <in.glb> <out.glb> <name> <longest side in m> [faces]
import bpy, sys, math
from mathutils import Vector, Matrix
a = sys.argv[sys.argv.index("--") + 1:]
src, out, name, size = a[0], a[1], a[2], float(a[3]); faces = int(a[4]) if len(a) > 4 else 12000
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in bpy.context.scene.objects: o.select_set(o.type == "MESH")
bpy.context.view_layer.objects.active = ms[0]
for o in ms:
    mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
if len(ms) > 1: bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
for o in list(bpy.context.scene.objects):
    if o is not ob: bpy.data.objects.remove(o)
ob.matrix_world = Matrix.Rotation(math.radians(180), 4, "Z") @ ob.matrix_world   # Pixal3D faces +Y
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
if "--level" in sys.argv:
    # The picture showed the board from above at a slant, so the model came out tilted: lay its flattest direction
    # (least spread of points) straight up and its longest one along X.
    import numpy as np
    P = np.array([v.co[:] for v in ob.data.vertices]); c = P.mean(0); w, V = np.linalg.eigh(np.cov((P - c).T))
    long_, mid, up = V[:, 2], V[:, 1], V[:, 0]
    if up[2] < 0: up = -up
    mid = np.cross(up, long_)
    M = Matrix([list(long_), list(mid), list(up)]).to_4x4()
    ob.matrix_world = M @ Matrix.Translation(Vector(-c)); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
vs = [v.co for v in ob.data.vertices]
lo = Vector([min(v[i] for v in vs) for i in range(3)]); hi = Vector([max(v[i] for v in vs) for i in range(3)])
k = size / max(hi - lo)
for v in ob.data.vertices:
    v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * k, (v.co.y - (lo.y + hi.y) / 2) * k, (v.co.z - lo.z) * k))
n0 = len(ob.data.polygons)
if n0 > faces:
    d = ob.modifiers.new("D", "DECIMATE"); d.ratio = faces / n0
    bpy.ops.object.modifier_apply(modifier="D")
bpy.ops.object.shade_smooth()
for m in ob.data.materials:
    if m: m.name = name
ob.name = name
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
print("PROP done", n0, "->", len(ob.data.polygons), "faces", [round(x, 3) for x in (hi - lo) * k])
