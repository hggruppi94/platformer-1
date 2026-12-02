import bpy, numpy as np, sys
out = sys.argv[sys.argv.index("--") + 1]
ob = next(o for o in bpy.data.objects if o.type == "MESH"); me = ob.data
uv = me.uv_layers.active.data; names = [s.material.name for s in ob.material_slots]
tris = {n: [] for n in names}
for p in me.polygons:
    pts = [tuple(uv[l].uv) for l in p.loop_indices]
    tris[names[p.material_index]].append(pts)
np.save(out, np.array([tris], dtype=object), allow_pickle=True)
print("UVDUMP", {k: len(v) for k, v in tris.items()}, me.uv_layers.active.name)
