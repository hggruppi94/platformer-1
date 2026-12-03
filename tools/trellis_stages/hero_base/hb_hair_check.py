# Does the hair stay on? Through every clip (every 3rd frame), with the body's keys at 0 and with girl, build and
# cheeks at full, the lowest height of the hair over the skin (below 0 = skin poking through), and the ponytail swung
# 0.5 rad on the "hair" bone.   blender -b hero_base_hair.blend --python hb_hair_check.py -- <json> <hair objects...>
import bpy, sys, json
from mathutils.bvhtree import BVHTree
from mathutils import Quaternion
a = sys.argv[sys.argv.index("--") + 1:]
OUT, HAIRS = a[0], a[1:]
sc = bpy.context.scene
body = bpy.data.objects["hero_base"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")


def setk(v):
    for o in [body] + [bpy.data.objects[h] for h in HAIRS]:
        for kb in o.data.shape_keys.key_blocks[1:]:
            kb.value = v.get(kb.name, 0.0)


def low(h):
    dg = bpy.context.evaluated_depsgraph_get(); dg.update()
    bm = body.evaluated_get(dg).to_mesh()
    tree = BVHTree.FromPolygons([v.co.copy() for v in bm.vertices], [tuple(p.vertices) for p in bm.polygons])
    body.evaluated_get(dg).to_mesh_clear()
    ob = bpy.data.objects[h]; em = ob.evaluated_get(dg).to_mesh()
    lo, under = 9.0, 0
    for v in em.vertices:
        loc, n, fi, d = tree.find_nearest(v.co)
        s = (v.co - loc).dot(n)
        lo = min(lo, s); under += s < 0
    ob.evaluated_get(dg).to_mesh_clear()
    return lo, under


res = {}
for h in HAIRS:
    out = {}
    for label, keys in (("keys 0", {}), ("girl+build+cheeks", {"girl": 1, "build": 1, "cheeks": 1})):
        setk(keys)
        LO, worst = 9.0, ("", 0, 0)
        for act in bpy.data.actions:
            rig.animation_data.action = act
            try:
                rig.animation_data.action_slot = act.slots[0]
            except Exception:
                pass
            f0, f1 = (int(round(x)) for x in act.frame_range)
            for f in range(f0, f1 + 1, 3):
                sc.frame_set(f)
                lo, under = low(h)
                if lo < LO:
                    LO, worst = lo, (act.name, f, under)
        rig.animation_data.action = None
        out[label] = {"lowest_mm": round(LO * 1000, 2), "where": worst[0], "frame": worst[1], "points_under": worst[2]}
        print("HAIRCHECK", h, label, out[label])
    setk({})
    for pb in rig.pose.bones:
        pb.matrix_basis.identity()
    hb = rig.pose.bones["hair"]; hb.rotation_mode = "QUATERNION"
    for ang in (0.5, -0.5):
        hb.rotation_quaternion = Quaternion((1, 0, 0), ang)
        lo, under = low(h)
        out[f"swing {ang}"] = {"lowest_mm": round(lo * 1000, 2), "points_under": under}
        print("HAIRCHECK", h, "hair bone", ang, out[f"swing {ang}"])
    hb.rotation_quaternion = (1, 0, 0, 0)
    res[h] = out
json.dump(res, open(OUT, "w"), indent=1)
