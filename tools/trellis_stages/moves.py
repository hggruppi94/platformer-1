# A character's own extra animations, put on its new rig (Melody, Nov 29 2026: the game plays her "dance" when she
# busks and at her stage show, and has her "sass"; the AI rig only had idle, walk, run, jump and wave). Each move is
# the old builder's (build_melody.py), with the places it reaches for worked out from the new body. Run before
# remesh.py, which keeps the actions it finds.
#   blender -b <rigged.blend> --python moves.py -- <out.blend> <move>[,<move>...]   (moves: dance, sass)
import bpy, sys, math
from pathlib import Path
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT, MOVES = a[0], a[1].split(",")
sys.path.insert(0, str(Path("C:/Users/hggru/Game_dev/Platformer 1/tools")))
import char_kit as CK                      # noqa: E402
from char_kit import Pose, X, Y            # noqa: E402

rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig)
rig.data.pose_position = "REST"
mw = rig.matrix_world
B = {b.name: (tuple(mw @ b.head_local), tuple(mw @ b.tail_local), b.parent.name if b.parent else None)
     for b in rig.data.bones}
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
C = Vector(B["chest"][0])
front = min((ob.matrix_world @ v.co).y for v in ob.data.vertices
            if abs((ob.matrix_world @ v.co).z - C.z) < 0.06 and abs((ob.matrix_world @ v.co).x) < 0.1)
print("MOVES chest", [round(c, 3) for c in C], "front of the chest at y", round(front, 3))


def dance(t):
    # her upbeat pop dance: bouncing on the beat, hips popping side to side, one arm up then the other
    ph = 2 * math.pi * t
    s = math.sin(ph)
    b = abs(math.sin(2 * ph))
    p = Pose(B)
    p.rel("hips", (Y, 0.12 * s))
    p.rel("spine", (Y, -0.08 * s))
    p.rel("chest", (Y, -0.06 * s))
    p.rel("head", (Y, 0.1 * s), (X, -0.06))
    up_l, up_r = max(0.0, s), max(0.0, -s)
    p.rel("upper_arm.L", (Y, 0.38 - 2.1 * up_l), (X, -0.2 * up_l))
    p.rel("upper_arm.R", (Y, -0.38 + 2.1 * up_r), (X, -0.2 * up_r))
    p.rel("forearm.L", (X, -0.4 - 0.5 * (1 - up_l)))
    p.rel("forearm.R", (X, -0.4 - 0.5 * (1 - up_r)))
    for sd in ("L", "R"):
        p.rel(f"thigh.{sd}", (X, -0.15 * b))
        p.rel(f"shin.{sd}", (X, 0.3 * b))
    p.offset = Vector((0, 0, 0.04 * b - 0.02))
    return p


def sass(t):
    # arms crossed in front of her chest, head tilted: "Mm-hm. Sure."
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    for sx, side in ((1, "L"), (-1, "R")):
        p.ik(f"upper_arm.{side}", f"forearm.{side}", (-0.08 * sx, front - 0.05, C.z - 0.03 + 0.02 * sx), (sx, -0.6, -0.6))
        p.aim(f"hand.{side}", Vector((-sx, -0.2, 0.1)))
    p.rel("spine", (X, -0.04))
    p.rel("head", (Y, 0.16 + 0.03 * s), (X, 0.05))
    p.rel("hips", (Y, -0.06))
    return p


def cheer(t):
    # both arms thrown up, bouncing on the toes (the Tuftlings' "cheer", like build_garden_folk.py's)
    b = abs(math.sin(2 * math.pi * t))
    p = Pose(B)
    p.rel("upper_arm.L", (Y, -1.6 - 0.15 * b))
    p.rel("upper_arm.R", (Y, 1.6 + 0.15 * b))
    p.rel("forearm.L", (Y, -0.25))
    p.rel("forearm.R", (Y, 0.25))
    p.rel("head", (X, -0.12))
    for sd in ("L", "R"):
        p.rel(f"thigh.{sd}", (X, -0.1 * (1 - b)))
        p.rel(f"shin.{sd}", (X, 0.2 * (1 - b)))
    p.offset = Vector((0, 0, 0.05 * b))
    return p


THIGH = (Vector(B["thigh.L"][1]) - Vector(B["thigh.L"][0])).length if "thigh.L" in B else 0.2


def sit(t):
    # sitting on the ground, knees up, hands on the knees, breathing (the Tuftlings' "sit")
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    for sd, sx in (("L", 1), ("R", -1)):
        p.rel(f"thigh.{sd}", (X, -1.45), (Y, 0.15 * sx))
        p.rel(f"shin.{sd}", (X, 1.5))
        p.rel(f"upper_arm.{sd}", (Y, 0.5 * sx), (X, -0.5))
        p.rel(f"forearm.{sd}", (X, -0.4))
    p.rel("spine", (X, 0.08 + 0.015 * s))
    p.rel("head", (X, -0.08))
    p.offset = Vector((0, 0, -0.95 * THIGH))
    return p


def float_(t):
    # hanging in the air on a jetpack (the little aliens' "float", like build_little_aliens.py's): legs dangling and
    # kicking slowly, arms out a little for balance, a gentle bob
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    for sd, sx in (("L", 1), ("R", -1)):
        k = s * sx
        p.rel(f"thigh.{sd}", (X, -0.25 + 0.12 * k))
        p.rel(f"shin.{sd}", (X, 0.45 - 0.1 * k))
        p.rel(f"upper_arm.{sd}", (Y, -0.35 * sx), (X, -0.15))
        p.rel(f"forearm.{sd}", (X, -0.3))
    p.rel("head", (X, 0.06 + 0.03 * s))
    p.offset = Vector((0, 0, 0.03 * s))
    return p


FN = {"dance": (40, dance), "sass": (60, sass), "cheer": (30, cheer), "sit": (90, sit), "float": (60, float_)}
for m in MOVES:
    if m in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[m])
    frames, fn = FN[m]
    CK.make_action(rig, m, frames, fn)
    print("MOVES made", m)
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("MOVES done", OUT)
