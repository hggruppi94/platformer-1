# Bramble's own parts and moves on her new rig (Nov 29 2026). The game plays her "snap" (Snappy, the flytrap on her
# left arm, lunges and bites: snappy.gd), "burrow", "under" and "sprout" (burrower.gd: she dives into the ground,
# travels as a mound and pops back up). This adds:
#   - "trap": a bone in Snappy's hinge (on hand.L, the old Bramble's name) carrying his upper jaw, so he can open and
#     snap shut;
#   - "rootlet.0".."rootlet.<n>": bones fanning out from her middle down each part of her roots, so they wriggle;
#   - her old builder's moves (build_plant_girl.py: sway, idle, walk/run shuffle, wave, jump, fall, under, burrow,
#     sprout, snap), with the roots wriggling in all of them.
# Run on rigged.blend before remesh.py (which keeps these actions).
#   blender -b <rigged.blend> --python plant.py -- <out.blend> [trap part, default Snappy] [roots part, default Roots]
import bpy, sys, math
from pathlib import Path
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
TRAP = a[1] if len(a) > 1 else "Snappy"
ROOTS = a[2] if len(a) > 2 else "Roots"
sys.path.insert(0, str(Path("C:/Users/hggru/Game_dev/Platformer 1/tools")))
import char_kit as CK                      # noqa: E402
from char_kit import Pose, X, Y, Z, ss     # noqa: E402

rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig)
rig.data.pose_position = "REST"
me = ob.data
mw = ob.matrix_world
rmw, rmwi = rig.matrix_world, rig.matrix_world.inverted()
co = [mw @ v.co for v in me.vertices]


def part_points(name):
    idx = next((i for i, m in enumerate(me.materials) if m.name == name), None)
    s = set()
    if idx is None:
        return s
    for p in me.polygons:
        if p.material_index == idx:
            s.update(p.vertices)
    return s


trap_v, root_v = part_points(TRAP), part_points(ROOTS)
hand_t = rmw @ rig.data.bones["hand.L"].tail_local
# Snappy is green outside and pink in his mouth, and only the pink sorts as his by colour: he's every point round
# the pink, on the hand's side, out past the hand
if trap_v:
    # (only Snappy-coloured points near the hand and under the head: purple leaves on her antlers matched his colour
    # too, and his jaw bone took half an antler with it)
    head_z = rmw @ rig.data.bones["head"].head_local
    trap_v = {i for i in trap_v if (co[i] - hand_t).length < 0.3 and co[i].z < head_z.z + 0.05}
if trap_v:
    jc = sum((co[i] for i in trap_v), Vector()) / len(trap_v)
    jr = sorted((co[i] - jc).length for i in trap_v)[int(0.9 * len(trap_v))]
    side = 1 if hand_t.x > 0 else -1
    trap_v = {i for i, c in enumerate(co) if (c - jc).length < 1.5 * jr + 0.02 and c.x * side > abs(hand_t.x) * 0.8}
NB = 6
print("PLANT", len(trap_v), "trap points,", len(root_v), "root points")

bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones
new_bones = []
if trap_v:
    tc = sum((co[i] for i in trap_v), Vector()) / len(trap_v)
    hinge = min((co[i] for i in trap_v), key=lambda c: (c - hand_t).length)
    hinge = hinge.lerp(tc, 0.35)
    d = (tc - hinge).normalized()
    b = eb.get("trap") or eb.new("trap")
    b.head, b.tail = rmwi @ hinge, rmwi @ (hinge + d * max(0.08, 2 * (tc - hinge).length))
    b.parent = eb["hand.L"]
    new_bones.append("trap")
if root_v:
    hips = eb["hips"]
    base = rmw @ hips.head
    rz = sorted(co[i].z for i in root_v)
    top_z, bot_z = rz[int(0.9 * len(rz))], rz[0]
    rmid = sum((co[i] for i in root_v), Vector()) / len(root_v)
    for k in range(NB):
        ang = 2 * math.pi * k / NB
        dirv = Vector((math.sin(ang), -math.cos(ang), 0))
        far = max((co[i] for i in root_v), key=lambda c: (c - rmid).dot(dirv) - 0.5 * c.z)
        h = Vector((rmid.x, rmid.y, top_z))
        b = eb.get(f"rootlet.{k}") or eb.new(f"rootlet.{k}")
        b.head, b.tail = rmwi @ h, rmwi @ Vector((far.x, far.y, max(far.z, bot_z + 0.01)))
        b.parent = hips
        new_bones.append(f"rootlet.{k}")
bpy.ops.object.mode_set(mode="OBJECT")
for n in new_bones:
    rig.pose.bones[n].rotation_mode = "QUATERNION"

# weights: Snappy's upper jaw follows the trap bone (points above the hinge line, across his middle); each root point
# goes to the rootlets whose direction it lies along, more the further down it is
groups = {g.name: g for g in ob.vertex_groups}


def group(n):
    if n not in groups:
        groups[n] = ob.vertex_groups.new(name=n)
    return groups[n]


def give(i, bone, w):
    for g in me.vertices[i].groups:
        ob.vertex_groups[g.group].add([i], g.weight * (1 - w), "REPLACE")
    group(bone).add([i], w, "REPLACE")


if trap_v:
    tb = rig.data.bones["trap"]
    th, tt = rmw @ tb.head_local, rmw @ tb.tail_local
    up = Vector((0, 0, 1))
    jaw = 0
    for i in trap_v:
        if (co[i] - th).dot(up) > 0.005:
            give(i, "trap", 1.0)
            jaw += 1
    print("PLANT Snappy's upper jaw", jaw, "points")
if root_v:
    rb = [(rmw @ rig.data.bones[f"rootlet.{k}"].head_local, rmw @ rig.data.bones[f"rootlet.{k}"].tail_local)
          for k in range(NB)]
    for i in root_v:
        c = co[i]
        down = min(1.0, max(0.0, (top_z - c.z) / max(1e-3, top_z - bot_z)))
        if down <= 0.05:
            continue
        ws = []
        for h, t in rb:
            dh = (t - h)
            dh.z = 0
            v = c - h
            v.z = 0
            cosang = v.normalized().dot(dh.normalized()) if v.length > 1e-4 else 0
            ws.append(max(0.0, cosang) ** 4)
        tot = sum(ws) or 1.0
        for g in me.vertices[i].groups:
            ob.vertex_groups[g.group].add([i], g.weight * (1 - down), "REPLACE")
        for k, w in enumerate(ws):
            if w / tot > 0.02:
                group(f"rootlet.{k}").add([i], down * w / tot, "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.vertex_group_normalize_all(lock_active=False)

B = {b.name: (tuple(rmw @ b.head_local), tuple(rmw @ b.tail_local), b.parent.name if b.parent else None)
     for b in rig.data.bones}
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
HAS_TRAP = "trap" in B
if HAS_TRAP:
    TD = (Vector(B["trap"][1]) - Vector(B["trap"][0])).normalized()
    TSIDE = TD.cross(Vector((0, 0, 1))).normalized()


def trap_open(p, amount):
    # 1 open (as built), 0 snapped shut: the upper jaw swings down about the hinge
    if HAS_TRAP:
        p.rel("trap", (TSIDE, -math.radians(50) * (1 - amount)))


def wriggle(p, t, amount=1.0, speed=1.0):
    # the roots curl and uncurl, each a little after the one before, like a plant feeling the soil
    for k in range(NB):
        n = f"rootlet.{k}"
        if n not in B:
            continue
        ph = 2 * math.pi * (speed * t + k / NB)
        p.rel(n, (X, 0.12 * amount * math.sin(ph)), (Y, 0.08 * amount * math.cos(ph)))


def sway(p, t, amount=1.0):
    s = math.sin(2 * math.pi * t)
    c = math.cos(2 * math.pi * t)
    p.rel("hips", (Y, 0.05 * s * amount), (X, 0.02 * c * amount))
    p.rel("spine", (Y, 0.04 * s * amount))
    p.rel("chest", (Y, 0.03 * s * amount))
    p.rel("head", (Y, -0.06 * math.sin(2 * math.pi * t - 0.8) * amount), (X, -0.03))


def arms_easy(p, t):
    s = math.sin(2 * math.pi * t)
    p.rel("upper_arm.R", (Y, -0.25 - 0.05 * s))
    p.rel("forearm.R", (X, -0.25))
    p.rel("upper_arm.L", (Y, 0.15 + 0.05 * s), (X, -0.2))
    p.rel("forearm.L", (X, -0.35))


def idle(t):
    p = Pose(B)
    sway(p, t)
    arms_easy(p, t)
    trap_open(p, 0.75 + 0.25 * math.sin(4 * math.pi * t))
    wriggle(p, t, 0.6)
    return p


def shuffle(t, speed=1.0):
    p = Pose(B)
    sway(p, t * 2, 1.3)
    arms_easy(p, t)
    s = math.sin(2 * math.pi * t)
    for sd, sg in (("L", 1), ("R", -1)):
        if f"thigh.{sd}" in B:
            p.rel(f"thigh.{sd}", (X, -0.12 * s * sg))
    p.offset = Vector((0, 0, 0.012 * abs(s)))
    trap_open(p, 0.8)
    wriggle(p, t, 1.6, 2 * speed)
    return p


def under(t):
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    p.rel("spine", (X, 0.3), (Z, 0.15 * s))
    p.rel("chest", (X, 0.2))
    p.rel("head", (X, 0.35))
    for sx, side in ((1, "L"), (-1, "R")):
        p.rel(f"upper_arm.{side}", (Y, 0.9 * sx), (X, -0.7))
        p.rel(f"forearm.{side}", (X, -1.4))
    trap_open(p, 0.0)
    wriggle(p, t, 2.0, 2)
    p.offset = Vector((0, 0, -0.05))
    return p


def burrow(t):
    k = ss(0.0, 0.35, t)
    d = ss(0.35, 1.0, t)
    p = Pose(B)
    p.rel("spine", (X, -0.1 * k + 0.3 * d))
    p.rel("head", (X, 0.2 * d))
    for sx, side in ((1, "L"), (-1, "R")):
        p.rel(f"upper_arm.{side}", (Y, (0.3 - 2.6 * k) * sx))
        p.rel(f"forearm.{side}", (X, -0.1))
    p.rel("root", (Z, 2 * math.pi * d))
    trap_open(p, 1.0 - k)
    wriggle(p, t, 2.0, 3)
    p.offset = Vector((0, 0, 0.08 * math.sin(math.pi * min(t / 0.5, 1.0))))
    return p


def sprout(t):
    k = ss(0.0, 0.4, t)
    b = math.sin(math.pi * ss(0.3, 1.0, t))
    p = Pose(B)
    p.rel("spine", (X, -0.12 * k))
    p.rel("chest", (X, -0.08 * k))
    p.rel("head", (X, -0.15 * k + 0.1 * b), (Y, 0.1 * math.sin(6 * math.pi * t) * (1 - t)))
    for sx, side in ((1, "L"), (-1, "R")):
        p.rel(f"upper_arm.{side}", (Y, (0.35 - 1.5 * k + 0.6 * b) * sx))
        p.rel(f"forearm.{side}", (X, -0.2))
    trap_open(p, k)
    wriggle(p, t, 1.5 * (1 - t), 3)
    p.offset = Vector((0, 0, 0.06 * b))
    return p


def snap(t):
    p = Pose(B)
    sway(p, t, 0.4)
    reach = ss(0.0, 0.3, t) * (1 - ss(0.5, 0.9, t))
    p.rel("upper_arm.R", (Y, -0.3))
    p.rel("upper_arm.L", (Y, 0.15 - 0.6 * reach), (X, -0.6 * reach))
    p.rel("forearm.L", (X, -0.3))
    p.rel("head", (Y, 0.15 * reach), (X, -0.05))
    if t < 0.3:
        o = 1.0 + 0.2 * ss(0, 0.3, t)
    elif t < 0.36:
        o = 0.0
    else:
        o = 0.1 * abs(math.sin(6 * math.pi * t)) * (1 - t)
    trap_open(p, o)
    wriggle(p, t, 0.5)
    return p


def wave(t):
    s = math.sin(4 * math.pi * t)
    p = Pose(B)
    sway(p, t, 0.5)
    p.rel("upper_arm.R", (Y, 1.5))                          # right arm: +Y raises it (char_kit)
    p.rel("forearm.R", (Y, 0.3 * s), (X, -0.4))
    p.rel("upper_arm.L", (Y, 0.15))
    trap_open(p, 0.8)
    wriggle(p, t, 0.6)
    return p


def fall(t):
    p = Pose(B)
    s = math.sin(2 * math.pi * t)
    p.rel("upper_arm.L", (Y, -1.0 + 0.15 * s))
    p.rel("upper_arm.R", (Y, 1.0 + 0.15 * s))
    p.rel("head", (X, 0.1))
    trap_open(p, 1.0)
    wriggle(p, t, 2.5, 3)
    return p


MOVES = [("idle", 72, idle), ("walk", 36, lambda t: shuffle(t)), ("run", 24, lambda t: shuffle(t, 1.5)),
         ("jump", 12, lambda t: sprout(min(t * 0.6, 1.0))), ("fall", 24, fall), ("wave", 40, wave),
         ("under", 40, under), ("burrow", 20, burrow), ("sprout", 24, sprout), ("snap", 48, snap),
         ("skate", 40, lambda t: shuffle(t, 0.5))]
if rig.animation_data:
    for tr in list(rig.animation_data.nla_tracks):
        rig.animation_data.nla_tracks.remove(tr)
for nm, frames, fn in MOVES:
    if nm in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[nm])
    CK.make_action(rig, nm, frames, fn)
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("PLANT done", OUT, [m[0] for m in MOVES])
