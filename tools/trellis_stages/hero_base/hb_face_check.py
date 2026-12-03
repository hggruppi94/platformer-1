# Do the face parts stay glued on? Through every clip (every 3rd frame), a head turn, and with the body's face keys at
# 0 and at full, the height of each part's points over the skin under them (nearest point, along the skin's normal).
# Glued: never below the skin, and never far off it.   blender -b hero_base_face.blend --python hb_face_check.py -- <json>
import bpy, sys, json, math
import numpy as np
from mathutils.bvhtree import BVHTree
from mathutils import Quaternion, Vector
OUT = sys.argv[sys.argv.index("--") + 1]
sc = bpy.context.scene
body = bpy.data.objects["hero_base"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
PARTS = ["Eyes Plain", "Eyes Star", "Lashes", "Brows", "Mouth Smile", "Mouth Grin", "Teeth Gap", "Tongue", "Freckles",
         "Crescent Mark", "Plaster", "Blush"]
FULL = {"cheeks": 1, "jaw": 1, "nose": 1, "chin": 1, "girl": 1, "build": 1}


def setk(v):
    for o in [body] + [bpy.data.objects[p] for p in PARTS]:
        for kb in o.data.shape_keys.key_blocks[1:]:
            kb.value = v.get(kb.name, 0.0)


def gaps():
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    bm = body.evaluated_get(dg).to_mesh()
    tree = BVHTree.FromPolygons([v.co.copy() for v in bm.vertices], [tuple(p.vertices) for p in bm.polygons])
    body.evaluated_get(dg).to_mesh_clear()
    lo, hi = 9.0, -9.0
    for p in PARTS:
        ob = bpy.data.objects[p]
        em = ob.evaluated_get(dg).to_mesh()
        for v in em.vertices:
            loc, n, fi, d = tree.find_nearest(v.co)
            s = (v.co - loc).dot(n)
            lo, hi = min(lo, s), max(hi, s)
        ob.evaluated_get(dg).to_mesh_clear()
    return lo, hi


res = {}
for label, keys in (("keys 0", {}), ("face keys full", FULL)):
    setk(keys)
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis.identity()
    lo, hi = gaps()
    out = {"rest": [round(lo * 1000, 2), round(hi * 1000, 2)]}
    hd = rig.pose.bones["head"]
    hd.rotation_mode = "QUATERNION"
    hd.rotation_quaternion = Quaternion((0, 0, 1), 0.8) @ Quaternion((1, 0, 0), 0.3)
    lo, hi = gaps()
    out["head turn"] = [round(lo * 1000, 2), round(hi * 1000, 2)]
    hd.rotation_quaternion = (1, 0, 0, 0)
    LO, HI = 9.0, -9.0
    for act in bpy.data.actions:
        rig.animation_data.action = act
        try:
            rig.animation_data.action_slot = act.slots[0]
        except Exception:
            pass
        f0, f1 = (int(round(x)) for x in act.frame_range)
        for f in range(f0, f1 + 1, 3):
            sc.frame_set(f)
            lo, hi = gaps()
            LO, HI = min(LO, lo), max(HI, hi)
    rig.animation_data.action = None
    out["all clips"] = [round(LO * 1000, 2), round(HI * 1000, 2)]
    res[label] = out
    print("GLUE", label, out, "(mm over the skin: lowest, highest)")
setk({})
json.dump(res, open(OUT, "w"), indent=1)
