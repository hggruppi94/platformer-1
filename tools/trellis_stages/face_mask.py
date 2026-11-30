# A mask, in the colour texture's own UV space, of the faces of a remeshed character inside a box (Nov 30 2026: the
# purple little alien came out of Pixal3D with the white stripe from the back of its helmet carried down over its
# face; tex_fill.py then paints the light smear in the masked part over with the colour round it).
#   blender -b rigged_remesh.blend --python face_mask.py -- <mask.json> <size, unused> xmin xmax ymin ymax zmin zmax
# (writes the faces' UV outlines, 0..1 with v down; Blender's Python has no PIL)
# (metres, in the character's rest pose: -Y is its front)
import bpy, sys
import numpy as np
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT, N = a[0], int(a[1])
x0, x1, y0, y1, z0, z1 = (float(v) for v in a[2:8])
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
rig.data.pose_position = "REST"
ob = max((o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig), key=lambda o: len(o.data.polygons))
bpy.context.view_layer.update()
me = ob.data
uv = me.uv_layers.active.data
polys = []
n = 0
mw = ob.matrix_world
for p in me.polygons:
    c = mw @ p.center
    if x0 < c.x < x1 and y0 < c.y < y1 and z0 < c.z < z1:
        polys.append([[uv[l].uv[0], 1 - uv[l].uv[1]] for l in p.loop_indices])
        n += 1
import json
json.dump(polys, open(OUT, "w"))
print("MASK", n, "faces", OUT)
