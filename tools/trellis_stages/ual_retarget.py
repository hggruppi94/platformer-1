# Copy Quaternius's Universal Animation Library (CC0; glTF copy in ai3d/quaternius/ual, the same files as the game
# repo's source_art/animations/quaternius_ual) onto one of our characters' rigs (the friends' bones: root, hips, spine,
# chest, head, upper_arm/forearm/hand, thigh/shin/foot .L/.R). Dec 3 2026, for the player hero (Hayden: "real
# animations for everything").
#   blender -b <rigged.blend> --python ual_retarget.py -- <UAL .gltf> <out.blend> <clips> [--aim]
#     clips: "idle=Idle_Loop,walk=Walk_Loop,..." (our name = UAL name). An existing action with our name is replaced.
#     "aim_run=Jog_Fwd_Loop+Pistol_Aim_Neutral" takes the legs and hips from the first and the arms, chest and head
#     from the second.
# How: each bone copies the direction its UAL bone points in, frame by frame, and the UAL bone's turn about that
# direction. UAL's mannequin stands in a T-pose and ours in an A-pose, so copying the turn alone would swing our arms
# into the body; matching directions doesn't care what the rest poses are. The hips' movement is scaled by the two
# hip heights, the loops stay on the spot (no root motion: the forward drift is taken out), and each grounded clip is
# raised or lowered so the lowest foot of the clip touches the floor where ours does at rest. Fingers, toes,
# shoulders and the neck have no bones of ours; the neck's turn goes into the head.
import bpy, sys, math
from mathutils import Matrix, Vector, Quaternion

a = sys.argv[sys.argv.index("--") + 1:]
UAL, OUT, CLIPS = a[0], a[1], a[2]
MAP = {"hips": "DEF-hips", "spine": "DEF-spine.001", "chest": "DEF-spine.003", "head": "DEF-head",
       "upper_arm.L": "DEF-upper_arm.L", "forearm.L": "DEF-forearm.L", "hand.L": "DEF-hand.L",
       "upper_arm.R": "DEF-upper_arm.R", "forearm.R": "DEF-forearm.R", "hand.R": "DEF-hand.R",
       "thigh.L": "DEF-thigh.L", "shin.L": "DEF-shin.L", "foot.L": "DEF-foot.L",
       "thigh.R": "DEF-thigh.R", "shin.R": "DEF-shin.R", "foot.R": "DEF-foot.R"}
UPPER = {"chest", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"}
AIRBORNE = {"jump", "fall", "swim", "tread", "dive", "glide"}   # not put back on the floor

rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.name == "NinaRig")
before = set(bpy.data.objects)
acts_before = set(bpy.data.actions)
bpy.ops.import_scene.gltf(filepath=UAL)
src = next(o for o in bpy.data.objects if o not in before and o.type == "ARMATURE")
for o in [o for o in bpy.data.objects if o not in before and o.type == "MESH"]:
    bpy.data.objects.remove(o)
ual_acts = {ac.name: ac for ac in bpy.data.actions if ac not in acts_before}
sc = bpy.context.scene
fps = sc.render.fps / sc.render.fps_base


def order(arm):
    out = []
    def walk(b):
        out.append(b)
        for c in b.children:
            walk(c)
    for b in arm.data.bones:
        if b.parent is None:
            walk(b)
    return out


T_ORDER = [b for b in order(rig) if b.name in MAP]
srest = {n: src.matrix_world @ src.data.bones[n].matrix_local for n in MAP.values()}
trest = {b.name: rig.matrix_world @ b.matrix_local for b in rig.data.bones}
# a turn that lines each of our bones' rest direction up with its UAL bone's rest direction
C = {}
for t, s in MAP.items():
    dt = (trest[t].to_3x3() @ Vector((0, 1, 0))).normalized()
    ds = (srest[s].to_3x3() @ Vector((0, 1, 0))).normalized()
    C[t] = dt.rotation_difference(ds)
s_hip = srest["DEF-hips"].translation.z
t_hip = trest["hips"].translation.z
K = t_hip / s_hip
print("UAL hips", round(s_hip, 3), "m, ours", round(t_hip, 3), "m, scale", round(K, 3), "at", fps, "fps")


def set_src(action):
    if src.animation_data is None:
        src.animation_data_create()
    src.animation_data.action = action
    try:
        src.animation_data.action_slot = action.slots[0]
    except Exception:
        pass


def sample(action):
    """UAL bone world matrices for every frame of the action"""
    set_src(action)
    f0, f1 = (int(round(x)) for x in action.frame_range)
    frames = []
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        frames.append({n: (src.matrix_world @ src.pose.bones[n].matrix).copy() for n in MAP.values()})
    return frames


def retarget(name, spec):
    parts = spec.split("+")
    base = sample(ual_acts[parts[0]])
    if len(parts) > 1:                                   # arms and chest from a second clip, held or looped
        over = sample(ual_acts[parts[1]])
        for i, fr in enumerate(base):
            o = over[i % len(over)]
            for t in UPPER:
                fr[MAP[t]] = o[MAP[t]]
    n = len(base)
    # hips: the UAL hips' movement from rest, scaled; the forward drift over the loop taken out
    hp = [fr["DEF-hips"].translation - srest["DEF-hips"].translation for fr in base]
    drift = (hp[-1] - hp[0]) / max(1, n - 1)
    hp = [(p - drift * i) * K for i, p in enumerate(hp)]
    if name in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[name])
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    if rig.animation_data is None:
        rig.animation_data_create()
    rig.animation_data.action = act
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.matrix_basis = Matrix.Identity(4)
    poses = []
    for i, fr in enumerate(base):
        W = {}
        for b in T_ORDER:
            s = MAP[b.name]
            D = fr[s].to_3x3() @ srest[s].to_3x3().inverted()          # the UAL bone's turn from its rest
            R = D @ C[b.name].to_matrix() @ trest[b.name].to_3x3()
            if b.name == "hips":
                pos = trest["hips"].translation + hp[i]
            else:
                pa = b.parent
                pos = W[pa.name] @ (pa.matrix_local.inverted() @ b.head_local) if pa.name in W else trest[b.name].translation
            W[b.name] = Matrix.Translation(pos) @ R.to_4x4()
        poses.append(W)
    # put grounded clips on the floor: the lowest foot tail over the clip meets our rest foot tail
    dz = 0.0
    if name not in AIRBORNE:
        rest_low = min((trest[f] @ Vector((0, rig.data.bones[f].length, 0))).z for f in ("foot.L", "foot.R"))
        low = min((W[f] @ Vector((0, rig.data.bones[f].length, 0))).z for W in poses for f in ("foot.L", "foot.R"))
        dz = rest_low - low
    inv = rig.matrix_world.inverted()
    prev = {}
    for i, W in enumerate(poses):
        f = i + 1
        for b in T_ORDER:
            pb = rig.pose.bones[b.name]
            M = W[b.name].copy()
            M.translation.z += dz            # only the hips' place is keyed; the rest follow it
            pb.matrix = inv @ M
            bpy.context.view_layer.update()
            q = pb.rotation_quaternion.copy()
            if b.name in prev and q.dot(prev[b.name]) < 0:      # same turn, other sign: keeps the keys from spinning
                q.negate()
                pb.rotation_quaternion = q
            prev[b.name] = q
            pb.keyframe_insert("rotation_quaternion", frame=f, group=b.name)
            if b.name == "hips":
                pb.keyframe_insert("location", frame=f, group=b.name)
        for pb in rig.pose.bones:
            if pb.name not in MAP:
                pb.matrix_basis = Matrix.Identity(4)
    rig.animation_data.action = None
    trk = rig.animation_data.nla_tracks.new()
    trk.name = name
    trk.strips.new(name, 1, act)
    trk.mute = True
    print("CLIP", name, "<-", spec, n, "frames", round(n / fps, 2), "s, floor", round(dz, 3))
    return act


for item in CLIPS.split(","):
    nm, spec = item.split("=")
    retarget(nm.strip(), spec.strip())
bpy.data.objects.remove(src)
for ac in ual_acts.values():
    if ac.users == 0:
        bpy.data.actions.remove(ac)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("UAL done", OUT)
