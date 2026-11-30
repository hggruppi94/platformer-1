# Whatever a character carries on its back rides on its back (Fennick, Nov 30 2026, Hayden: "strap his bow to his
# back"). The voxel weights give a bow or quiver near the shoulders some of the arm bones, so it swings out with the
# arm. Points of the given parts that sit behind the body (further back than the chest by more than `gap` metres)
# are weighted to the chest alone (the spine and hips share the lower ones), so they move with the back.
#   blender -b <rigged.blend> --python strap.py -- <out.blend> <part>[,<part>...] [gap m, default 0.05]
import bpy, sys
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT, PARTS = a[0], a[1].split(",")
GAP = float(a[2]) if len(a) > 2 else 0.05
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig)
me = ob.data
bones = {b.name: (rig.matrix_world @ b.head_local, rig.matrix_world @ b.tail_local) for b in rig.data.bones}
chest_y = bones["chest"][0].y
hip_z, chest_z = bones["spine"][0].z, bones["chest"][0].z
mats = {i for i, m in enumerate(me.materials) if m and m.name.split(".")[0] in PARTS}
pick = set()
for p in me.polygons:
    if p.material_index in mats:
        pick.update(p.vertices)
groups = {g.name: g for g in ob.vertex_groups}
for n in ("chest", "spine"):
    if n not in groups:
        groups[n] = ob.vertex_groups.new(name=n)
moved = 0
for i in pick:
    v = me.vertices[i]
    co = ob.matrix_world @ v.co
    if co.y < chest_y + GAP:                         # forward is -Y: only what's behind the back
        continue
    for g in list(v.groups):
        ob.vertex_groups[g.group].remove([i])
    if co.z >= chest_z:
        groups["chest"].add([i], 1.0, "REPLACE")
    else:
        k = max(0.0, min(1.0, (co.z - hip_z) / max(1e-4, chest_z - hip_z)))
        groups["chest"].add([i], k, "REPLACE")
        groups["spine"].add([i], 1.0 - k, "REPLACE")
    moved += 1
print("STRAP", moved, "points of", PARTS, "now ride on the back")
bpy.ops.wm.save_as_mainfile(filepath=OUT)
