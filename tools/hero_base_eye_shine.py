# The eye shine stays its own size on a bigger eye (Dec 3 2026, the slider-limits check): the eye_size key scaled the
# shine with the rest of the eye, and at full size the Starry eyes' four-point sparkles grew into big crosses. Now each
# shine only moves with its eye: every point of a shine takes its sparkle's average move in eye_size.
#   blender -b source_art/characters/hero_base.blend --python tools/hero_base_eye_shine.py
import bpy
import numpy as np

for name in ["Eyes Plain", "Eyes Star", "Eyes Shimmer"]:
    ob = bpy.data.objects[name]
    me = ob.data
    shine = [m.name for m in me.materials].index("Eye Shine")
    kb = me.shape_keys.key_blocks
    B = np.array([v.co[:] for v in kb[0].data])
    K = np.array([v.co[:] for v in kb["eye_size"].data])
    # each sparkle: the shine faces joined by shared points
    parent = list(range(len(me.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    pts = set()
    for p in me.polygons:
        if p.material_index == shine:
            vs = list(p.vertices)
            pts.update(vs)
            for v in vs[1:]:
                parent[find(v)] = find(vs[0])
    groups = {}
    for v in pts:
        groups.setdefault(find(v), []).append(v)
    D = K - B
    for vs in groups.values():
        D[vs] = D[vs].mean(0)
    kb["eye_size"].data.foreach_set("co", (B + D).ravel())
    print("SHINE", name, len(groups), "sparkles")
bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)
