# Version A of Rex's legs (Nov 29 2026, Hayden: "Try both of these and see what works"): his walk, run and idle
# copied from Quaternius's animated Husky (CC0, from poly.pizza/m/wcWiuEqwzq; kept outside the project in
# ai3d/quaternius), not keyed by us. The husky's skeleton is nothing like Rex's (three-bone hind legs, a five-bone
# neck, a six-bone tail, much bigger), so bones aren't copied one by one. Instead, for every frame:
#   - each paw's path relative to the body (the husky's front feet and hind hocks, where Rex's ankles are), scaled by
#     how long each leg is, is where Rex's ankles go, reached by char_kit's two-bone IK;
#   - the turn of the husky's back, front body, neck, head and tail from their rest pose turns Rex's hips, chest,
#     neck, head and tail the same way;
#   - the husky's bob up and down, scaled the same way, moves Rex's root.
# Replaces the rig's "walk", "run" and "idle"; the rest (skate, jump, fall, growl) are left as they are.
#   blender -b <rigged.blend> --python quad_retarget.py -- <husky.glb> <out.blend> [walk,run,idle]
# The last argument picks which to copy (Hayden chose the husky's walk and idle with quad_gait.py's trot and run).
import bpy, sys, math
from pathlib import Path
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
ONLY = a[2].split(",") if len(a) > 2 else ["walk", "run", "idle"]
sys.path.insert(0, str(Path("C:/Users/hggru/Game_dev/Platformer 1/tools")))
import char_kit as CK                      # noqa: E402
from char_kit import Pose                  # noqa: E402

rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
rig.data.pose_position = "REST"
mw = rig.matrix_world
B = {b.name: (tuple(mw @ b.head_local), tuple(mw @ b.tail_local), b.parent.name if b.parent else None)
     for b in rig.data.bones}
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"

before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=SRC)
new = [o for o in bpy.data.objects if o not in before]
src = next(o for o in new if o.type == "ARMATURE")
for tr in src.animation_data.nla_tracks:
    tr.mute = True
SRC_FPS = 24.0


def act(name):
    return bpy.data.actions.get(name) or bpy.data.actions["AnimalArmature|" + name]


def end_pos(bone):
    """World place of a leaf bone's end (glTF gives each leaf an <bone>_end node)."""
    return bpy.data.objects[bone + "_end"].matrix_world.translation.copy()


def head_pos(bone):
    return src.matrix_world @ src.pose.bones[bone].head


def wrot(bone):
    return (src.matrix_world @ src.pose.bones[bone].matrix).to_3x3().normalized()


# what each of Rex's ankles follows on the husky
LEGS = {"LF": ("upper_front.L", "lower_front.L", "paw_front.L", "FrontUpperLeg.L", lambda: end_pos("FrontLowerLeg.L")),
        "RF": ("upper_front.R", "lower_front.R", "paw_front.R", "FrontUpperLeg.R", lambda: end_pos("FrontLowerLeg.R")),
        "LH": ("thigh.L", "shin.L", "paw_back.L", "BackLeg.L", lambda: head_pos("BackLowerLeg.L")),
        "RH": ("thigh.R", "shin.R", "paw_back.R", "BackLeg.R", lambda: head_pos("BackLowerLeg.R"))}
TURNS = {"hips": "Back", "chest": "Torso3", "neck": "Neck2", "head": "Head", "tail1": "Tail2", "tail2": "Tail4"}
TURNS = {k: v for k, v in TURNS.items() if k in B}

# the husky at rest
src.data.pose_position = "REST"
bpy.context.view_layer.update()
REST = {k: (head_pos(v[3]), v[4]()) for k, v in LEGS.items()}
REST_ROT = {k: wrot(v) for k, v in TURNS.items()}
REST_BODY = head_pos("Back")
src.data.pose_position = "POSE"

SCALE = {}
for k, (up, low, paw, top, _) in LEGS.items():
    rex_h = Vector(B[up][0]).z - Vector(B[low][1]).z
    src_h = REST[k][0].z - REST[k][1].z
    SCALE[k] = rex_h / src_h
BODY_SCALE = (SCALE["LF"] + SCALE["LH"]) / 2
print("RETARGET leg scales", {k: round(v, 3) for k, v in SCALE.items()})


def sample(action):
    """The husky's landmarks for every frame of one of its actions."""
    src.animation_data.action = action
    f0, f1 = int(action.frame_range[0]), int(action.frame_range[1])
    out = []
    for f in range(f0, f1 + 1):
        bpy.context.scene.frame_set(f)
        bpy.context.view_layer.update()
        out.append({"ankle": {k: v[4]() - REST[k][1] for k, v in LEGS.items()},
                    "turn": {k: wrot(v) @ REST_ROT[k].inverted() for k, v in TURNS.items()},
                    "body": head_pos("Back") - REST_BODY})
    return out


def lerp_frame(frames, t):
    """The husky's landmarks at t (0..1) through a loop, eased between its frames."""
    n = len(frames) - 1
    x = t * n
    i = min(int(x), n - 1)
    w = x - i
    a, b = frames[i], frames[i + 1]
    return {"ankle": {k: a["ankle"][k].lerp(b["ankle"][k], w) for k in a["ankle"]},
            "turn": {k: a["turn"][k].to_quaternion().slerp(b["turn"][k].to_quaternion(), w).to_matrix()
                     for k in a["turn"]},
            "body": a["body"].lerp(b["body"], w)}


def retarget(frames):
    def fn(t):
        s = lerp_frame(frames, t)
        p = Pose(B)
        for k, R in s["turn"].items():
            p.set_abs(k, R)
        p.offset = Vector((0, 0, s["body"].z * BODY_SCALE))
        for k, (up, low, paw, top, _) in LEGS.items():
            d = s["ankle"][k] * SCALE[k]
            d.x = 0.0                                      # Rex's paws stay under him (his legs are short and wide)
            tgt = Vector(B[low][1]) + d
            pole = Vector((0, 1, 0)) if k.endswith("F") else Vector((0, -1, 0))
            p.ik(up, low, tgt, pole)
            lift = max(0.0, d.z) / max(1e-6, 0.25 * (Vector(B[up][0]).z - Vector(B[low][1]).z))
            curl = (1.0 if k.endswith("F") else 0.5) * min(1.0, lift)
            p.set_abs(paw, Matrix.Rotation(curl, 3, "X"))   # flat on the ground, toes folding under in the air
        return p
    return fn


for name, src_name in (("walk", "Walk"), ("run", "Gallop"), ("idle", "Idle")):
    if name not in ONLY:
        continue
    frames = sample(act(src_name))
    n = round((len(frames) - 1) * 30.0 / SRC_FPS)           # same real time at the game's 30 frames a second
    if name in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[name])
    for tr in list(rig.animation_data.nla_tracks):
        if tr.name == name:
            rig.animation_data.nla_tracks.remove(tr)
    CK.make_action(rig, name, n, retarget(frames))
    print("RETARGET", name, "from", src_name, len(frames), "frames ->", n)

for o in new:
    bpy.data.objects.remove(o, do_unlink=True)
for ac in list(bpy.data.actions):
    if ac.name.startswith("AnimalArmature|") or ac.name in ("Attack", "Death", "Eating", "Gallop", "Gallop_Jump", "Idle",
                                                            "Idle_2", "Idle_2_HeadLow", "Idle_HitReact_Left",
                                                            "Idle_HitReact_Right", "Jump_ToIdle", "Walk"):
        bpy.data.actions.remove(ac)
for m in list(bpy.data.meshes):
    if m.users == 0:
        bpy.data.meshes.remove(m)
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("RETARGET done", OUT)
