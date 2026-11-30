# The little aliens' "snout" bone on an AI-made rig (Nov 30 2026): the game stretches every alien's snout longer or
# shorter, fatter or thinner (scripts/little_aliens.gd vary_snout: the bone runs out from the face along its own Y),
# so no two in a crowd look the same. The snout is the part of the head that sticks out furthest in front (-Y) at
# the height of the middle of the face; the bone runs from where it meets the face out to its tip, and the points
# round it follow it alone. Run after rig.py, before remesh.py (which carries the weights across).
#   blender -b <rigged.blend> --python snout.py -- <out.blend> [band low, band high: how far up the head to look for
#       the tip, from the neck (0) to the top (1); default 0.15 0.5] [how far either side of the middle, the same
#       way; default 0.08: the purple one's big eyes nearly meet over its little button nose]
import bpy, sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1:][0]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig)
rig.data.pose_position = "REST"
mw, ow = rig.matrix_world, ob.matrix_world
head = rig.data.bones["head"]
h0, h1 = mw @ head.head_local, mw @ head.tail_local
P = [ow @ v.co for v in ob.data.vertices]
# the face's band: between the neck and the top of the head, nearer the bottom (the eyes and snout sit low on these
# big heads); the tip is the front-most point in it, near the middle
lo, hi = h0.z, max(p.z for p in P)
# (kept narrow and off the bottom: the little aliens' helmet rim runs round the face and its lowest point sticks out
# as far as a button nose)
BAND = [float(x) for x in sys.argv[sys.argv.index("--") + 2:][:3]] + [0.15, 0.5, 0.08][len(sys.argv[sys.argv.index("--") + 2:][:3]):]
band = [i for i, p in enumerate(P) if lo + BAND[0] * (hi - lo) < p.z < lo + BAND[1] * (hi - lo)
        and abs(p.x - h0.x) < BAND[2] * (hi - lo)]
tip_i = min(band, key=lambda i: P[i].y)
tip = P[tip_i]
# the face's front round the snout: the front-most points a little to each side of it
side = [p for p in P if p.y < 0 and 0.12 * (hi - lo) < abs(p.x - tip.x) < 0.2 * (hi - lo) and abs(p.z - tip.z) < 0.08 * (hi - lo)]
face_y = min(p.y for p in side) if side else tip.y + 0.15 * (hi - lo)
base = Vector((tip.x, face_y, tip.z))
reach = max(face_y - tip.y, 0.02)
print("SNOUT tip", [round(c, 3) for c in tip], "face at y", round(face_y, 3), "sticks out", round(reach, 3))

bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones.new("snout")
inv = mw.inverted()
eb.head = inv @ (base + Vector((0, reach * 0.15, 0)))     # a touch inside the face, so the snout's root moves too
eb.tail = inv @ tip
eb.parent = rig.data.edit_bones["head"]
eb.use_deform = True
bpy.ops.object.mode_set(mode="OBJECT")

# weights: points in front of the face near the snout's line follow the snout alone
vg = ob.vertex_groups.get("snout") or ob.vertex_groups.new(name="snout")
r = max(reach * 1.1, 0.06 * (hi - lo))
moved = 0
for i, p in enumerate(P):
    if p.y > face_y + reach * 0.1:
        continue
    d = Vector((p.x - tip.x, 0, p.z - tip.z)).length
    if d > r:
        continue
    w = 1.0 if d < r * 0.7 else (r - d) / (r * 0.3)
    if w >= 1.0:
        for g in ob.vertex_groups:
            if g.name != "snout":
                try:
                    g.remove([i])
                except RuntimeError:
                    pass
    else:
        for g in ob.vertex_groups:
            if g.name != "snout":
                try:
                    g.add([i], g.weight(i) * (1.0 - w), "REPLACE")
                except RuntimeError:
                    pass
    vg.add([i], w, "REPLACE")
    moved += 1
print("SNOUT weighted", moved, "points")
bpy.ops.wm.save_as_mainfile(filepath=OUT)
