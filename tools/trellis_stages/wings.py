# Wings that flap, for a rigged character with wings on its back (Pip, Nov 28 2026). Adds "wing.L" and "wing.R" bones
# on the chest (the old Pip's names, so the game's Hover Wings ride and anything else that reads them still works),
# gives the wing faces to them (the part named in the json, outside the body's middle), flutters them in every action
# (a little standing, more walking and running) and adds a "fly" action (the Hover Wings ride's), with big fast flaps.
#   blender -b <rigged.blend> --python wings.py -- <out.blend> [parts, comma separated, default "Wings"]
import bpy, sys, math
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
PARTS = a[1].split(",") if len(a) > 1 else ["Wings"]   # the parts the wings may have been sorted into
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig)
me = ob.data
mw = ob.matrix_world
idx = {i for i, m in enumerate(me.materials) if m.name in PARTS}
cand = set()
for p in me.polygons:
    if p.material_index in idx:
        cand.update(p.vertices)
co = {i: mw @ me.vertices[i].co for i in range(len(me.vertices))}
body_y = sum(c.y for c in co.values()) / len(co)
wing_y = sum(co[i].y for i in cand) / max(1, len(cand))
back = 1 if wing_y > body_y else -1                 # the wings are on the back, whichever way the rig faces
rmw = rig.matrix_world
hb = rig.data.bones["head"]
hh, ht = rmw @ hb.head_local, rmw @ hb.tail_local
head_c, head_r = (hh + ht) / 2, 0.5 * (ht - hh).length
cy = (rmw @ rig.data.bones["chest"].head_local).y
# a wing point: wing- (or mane-) coloured, behind the body's middle, and outside the head (Pip, Nov 28: the colour
# sort calls some pink and purple wing bits mane and some mane strands wing, so the shape decides)
wing_v = {i for i in cand if (co[i].y - cy) * back > 0.0 and (co[i] - head_c).length > head_r
          # and not the antennae: above the head's middle, close in and not far behind (they lean back a little and
          # were flapping with the wings)
          and not (co[i].z > head_c.z and abs(co[i].x) < 0.3 and (co[i].y - cy) * back < 0.12)}
# the root, between the shoulder blades: just under the neck, a little behind the middle
wz = hh.z - 0.03
wy = cy + 0.06 * back
print("WINGS", len(wing_v), "of", len(cand), "points, back is", "+Y" if back > 0 else "-Y", "root y", round(wy, 3),
      "z", round(wz, 3))

bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
inv = rmw.inverted()
for side, sx in (("L", 1), ("R", -1)):
    nm = f"wing.{side}"
    eb = rig.data.edit_bones.get(nm) or rig.data.edit_bones.new(nm)
    eb.head = inv @ Vector((0.03 * sx, wy, wz))
    eb.tail = inv @ Vector((0.35 * sx, wy + 0.04 * back, wz + 0.08))
    eb.roll = 0
    eb.parent = rig.data.edit_bones["chest"]
    eb.use_connect = False
bpy.ops.object.mode_set(mode="OBJECT")
for side in ("L", "R"):
    rig.pose.bones[f"wing.{side}"].rotation_mode = "QUATERNION"

# weights: a wing point belongs to its wing more the further out from the middle it is, the rest stays on the chest
groups = {g.name: g for g in ob.vertex_groups}
for nm in ("wing.L", "wing.R"):
    if nm not in groups:
        groups[nm] = ob.vertex_groups.new(name=nm)
for i in wing_v:
    c = co[i]
    k = min(1.0, max(0.0, (abs(c.x) - 0.04) / 0.08))
    k = k * k * (3 - 2 * k)
    if k <= 0:
        continue
    for g in me.vertices[i].groups:
        ob.vertex_groups[g.group].add([i], g.weight * (1 - k), "REPLACE")
    side = "L" if c.x > 0 else "R"
    groups[f"wing.{side}"].add([i], k, "REPLACE")         # the old weights, scaled by 1 - k, make up the rest
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.vertex_group_normalize_all(lock_active=False)


def flap_q(side, ang):
    """The wing turned up by ang about the body's front-to-back axis, as a pose rotation in the bone's own frame."""
    sx = 1 if side == "L" else -1
    M = rig.data.bones[f"wing.{side}"].matrix_local.to_3x3()
    R = Matrix.Rotation(ang * sx, 3, Vector((0, back, 0)))
    return (M.inverted() @ R @ M).to_quaternion()


def add_flaps(act, amp, cycles, rest=0.0):
    rig.animation_data_create()
    rig.animation_data.action = act
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    n = max(1, f1 - f0)
    for f in range(f0, f1 + 1):
        t = (f - f0) / n
        a_ = rest + amp * math.sin(2 * math.pi * cycles * t)
        for side in ("L", "R"):
            pb = rig.pose.bones[f"wing.{side}"]
            pb.rotation_quaternion = flap_q(side, a_)
            pb.keyframe_insert("rotation_quaternion", frame=f)
    rig.animation_data.action = None


FLAP = {"idle": (0.12, 2), "walk": (0.18, 2), "run": (0.3, 3), "jump": (0.5, 2), "fall": (0.6, 4), "wave": (0.12, 2),
        "skate": (0.2, 2)}
for act in list(bpy.data.actions):
    amp, cyc = FLAP.get(act.name, (0.12, 2))
    add_flaps(act, amp, cyc)
    print("WINGS flaps in", act.name)
if "fly" in bpy.data.actions:
    bpy.data.actions.remove(bpy.data.actions["fly"])
src = bpy.data.actions.get("idle") or bpy.data.actions[0]
fly = src.copy()
fly.name = "fly"
fly.use_fake_user = True
add_flaps(fly, 0.65, 6, rest=0.15)
tr = rig.animation_data.nla_tracks.new()                 # stored like char_kit's make_action, so it's exported too
tr.name = "fly"
tr.strips.new("fly", int(fly.frame_range[0]), fly)
tr.mute = True
print("WINGS fly made from", src.name)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("WINGS done", OUT)
