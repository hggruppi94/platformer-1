# A character's own extra animations, put on its new rig (Melody, Nov 29 2026: the game plays her "dance" when she
# busks and at her stage show, and has her "sass"; the AI rig only had idle, walk, run, jump and wave). Each move is
# the old builder's (build_melody.py), with the places it reaches for worked out from the new body. Run before
# remesh.py, which keeps the actions it finds.
#   blender -b <rigged.blend> --python moves.py -- <out.blend> <move>[,<move>...]   (moves: the FN table below)
import bpy, sys, math
from pathlib import Path
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT, MOVES = a[0], a[1].split(",")
sys.path.insert(0, str(Path("C:/Users/hggru/Game_dev/Platformer 1/tools")))
import char_kit as CK                      # noqa: E402
from char_kit import Pose, X, Y, Z         # noqa: E402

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


# --- the player hero's moves (Dec 3 2026): the ones Quaternius's library hasn't got (ual_retarget.py makes the rest).
# Front is -Y; rel() turns are about world axes from the parent: X- swings a thigh or arm forward, X+ bends a knee or
# leans the spine forward, Y- lifts the left arm out and up (Y+ the right), Z+ turns the head to its left.
def _ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def _arms_down(p, k=1.0):
    p.rel("upper_arm.L", (Y, 0.3 * k)); p.rel("upper_arm.R", (Y, -0.3 * k))


def idle_look(t):
    # standing, breathing, glancing to the left, back, then to the right
    s = math.sin(2 * math.pi * t)
    look = 0.75 * (_ease((t - 0.12) / 0.1) - _ease((t - 0.38) / 0.1)) - 0.75 * (_ease((t - 0.58) / 0.1) - _ease((t - 0.84) / 0.1))
    p = Pose(B)
    _arms_down(p)
    p.rel("forearm.L", (X, -0.15)); p.rel("forearm.R", (X, -0.15))
    p.rel("spine", (X, 0.01 * s))
    p.rel("chest", (Z, 0.2 * look), (X, 0.015 * s))
    p.rel("head", (Z, 0.6 * look))
    return p


def wall_slide(t):
    # sliding down a wall on her left: left hand and left foot on it, right arm out for balance, a little judder
    j = 0.03 * math.sin(2 * math.pi * 3 * t)
    p = Pose(B)
    p.rel("hips", (Y, 0.18))
    p.rel("upper_arm.L", (Y, -1.9 + j), (X, -0.2)); p.rel("forearm.L", (Y, 0.6))
    p.rel("upper_arm.R", (Y, 1.1 - j)); p.rel("forearm.R", (X, -0.3))
    p.rel("thigh.L", (Y, -0.55), (X, -0.3)); p.rel("shin.L", (X, 0.7))
    p.rel("thigh.R", (X, -0.15 + j)); p.rel("shin.R", (X, 0.35))
    p.rel("head", (Z, -0.4), (X, 0.1))
    return p


def climb(t):
    # climbing a wall in front: one hand reaches up while the other pulls down, the opposite knee comes up
    ph = 2 * math.pi * t
    p = Pose(B)
    for sd, sg in (("L", 1), ("R", -1)):
        up = 0.5 + 0.5 * math.sin(ph) * sg            # 1 = reaching high, 0 = pulled down by the chest
        p.rel(f"upper_arm.{sd}", (X, -1.6 - 1.2 * up), (Y, -0.25 * sg))
        p.rel(f"forearm.{sd}", (X, -1.4 * (1 - up) - 0.2))
        knee = 1 - up
        p.rel(f"thigh.{sd}", (X, -0.25 - 0.9 * knee))
        p.rel(f"shin.{sd}", (X, 0.4 + 1.0 * knee))
    p.rel("spine", (X, 0.08), (Y, 0.06 * math.sin(ph)))
    p.rel("head", (X, -0.25))
    p.offset = Vector((0, 0, 0.015 * math.sin(2 * ph)))
    return p


def ledge_hang(t):
    # hanging from a ledge by both hands, legs dangling, swaying gently
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    for sd, sg in (("L", 1), ("R", -1)):
        p.rel(f"upper_arm.{sd}", (X, -2.75), (Y, -0.2 * sg))
        p.rel(f"forearm.{sd}", (X, -0.15))
        p.rel(f"thigh.{sd}", (X, -0.08 + 0.1 * s * sg))
        p.rel(f"shin.{sd}", (X, 0.25 + 0.08 * s))
    p.rel("hips", (X, 0.06 * s))
    p.rel("head", (X, -0.15))
    return p


def glide(t):
    # gliding: arms out wide, body tipped forward, legs trailing, a slow bank from side to side
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    p.rel("hips", (X, 0.75), (Y, 0.18 * s))
    p.rel("upper_arm.L", (Y, -1.25 - 0.06 * s), (X, 0.15)); p.rel("upper_arm.R", (Y, 1.25 - 0.06 * s), (X, 0.15))
    p.rel("forearm.L", (Y, -0.1)); p.rel("forearm.R", (Y, 0.1))
    for sd, sg in (("L", 1), ("R", -1)):
        p.rel(f"thigh.{sd}", (X, 0.15 + 0.08 * s * sg), (Y, -0.08 * sg))
        p.rel(f"shin.{sd}", (X, 0.35))
    p.rel("head", (X, -0.7))
    return p


def dive(t):
    # diving: arms swing forward to a point over the head and the body tips over into a head-first entry
    e = _ease(t / 0.6)
    p = Pose(B)
    p.rel("hips", (X, 1.5 * _ease((t - 0.2) / 0.8)))
    for sd in ("L", "R"):
        p.rel(f"upper_arm.{sd}", (X, -0.6 - 2.3 * e))
        p.rel(f"forearm.{sd}", (X, -0.2 * (1 - e)))
        p.rel(f"thigh.{sd}", (X, -0.5 * (1 - e)))
        p.rel(f"shin.{sd}", (X, 0.8 * (1 - e)))
    p.rel("head", (X, 0.25 * e))
    p.offset = Vector((0, 0, -0.06 * (1 - e)))
    return p


def sleep(t):
    # asleep, curled on her right side, breathing slowly
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    p.rel("hips", (Y, -1.5))
    p.rel("spine", (X, 0.3 + 0.02 * s))
    p.rel("chest", (X, 0.15 + 0.02 * s))
    p.rel("head", (X, 0.3))
    for sd in ("L", "R"):
        p.rel(f"thigh.{sd}", (X, -1.25))
        p.rel(f"shin.{sd}", (X, 1.4))
        p.rel(f"upper_arm.{sd}", (X, -1.25))
        p.rel(f"forearm.{sd}", (X, -1.3))
    hz = B["hips"][0][2]
    p.offset = Vector((0.12, 0, -hz + 0.13))
    return p


def _skater(p, crouch=0.4, knee=0.75):
    # the riding stance of remesh.py's "skate": both feet on the deck, knees soft, looking where she's going
    for sd in ("L", "R"):
        p.rel(f"thigh.{sd}", (X, -crouch)); p.rel(f"shin.{sd}", (X, knee)); p.rel(f"foot.{sd}", (X, -0.35))
    p.rel("head", (Z, 1.0), (X, -0.08))


def push(t):
    # kick-pushing along (the skateboard's push_anim in rides.gd): the front (left) leg bends on the deck while the back
    # (right) foot reaches down and pushes back along the ground
    ph = 2 * math.pi * t
    k = 0.5 + 0.5 * math.sin(ph)                    # 1 = foot pushed right back
    p = Pose(B)
    _skater(p, 0.55, 1.0)
    p.rel("thigh.R", (Y, 0.15 + 0.5 * k), (X, -0.1 - 0.25 * (1 - k)))
    p.rel("shin.R", (X, 0.15 + 0.5 * (1 - k)))
    p.rel("foot.R", (X, 0.2))
    p.rel("spine", (X, 0.18), (Y, 0.08 * math.sin(ph)))
    p.rel("upper_arm.L", (Y, 0.25 - 0.25 * k), (X, -0.3 * k)); p.rel("upper_arm.R", (Y, -0.25 - 0.25 * (1 - k)), (X, 0.3 * k))
    p.offset = Vector((0, 0, -0.09))
    return p


def ollie(t):
    # crouch, pop, tuck in the air, land soft
    c = _ease(t / 0.3) * (1 - _ease((t - 0.3) / 0.12))
    pop = _ease((t - 0.3) / 0.12) * (1 - _ease((t - 0.45) / 0.1))
    tuck = _ease((t - 0.42) / 0.15) * (1 - _ease((t - 0.8) / 0.2))
    p = Pose(B)
    _skater(p, 0.4 + 0.5 * c - 0.25 * pop + 0.8 * tuck, 0.75 + 0.8 * c - 0.5 * pop + 1.1 * tuck)
    for sd, sg in (("L", 1), ("R", -1)):
        p.rel(f"upper_arm.{sd}", (Y, sg * (0.35 - 0.6 * pop - 0.5 * tuck)), (X, -0.3 * tuck))
        p.rel(f"forearm.{sd}", (X, -0.3 - 0.3 * tuck))
    p.rel("spine", (X, 0.14 + 0.25 * c + 0.2 * tuck))
    p.offset = Vector((0, 0, -0.05 - 0.07 * c + 0.03 * pop + 0.05 * tuck))
    return p


def grind(t):
    # grinding a rail: low balanced crouch, arms out wide, wobbling a little
    s = math.sin(2 * math.pi * t); w = math.sin(2 * math.pi * 2 * t)
    p = Pose(B)
    _skater(p, 0.6, 1.05)
    p.rel("upper_arm.L", (Y, -1.1 + 0.12 * s)); p.rel("upper_arm.R", (Y, 1.1 + 0.12 * s))
    p.rel("forearm.L", (Y, -0.2)); p.rel("forearm.R", (Y, 0.2))
    p.rel("spine", (X, 0.2), (Y, 0.07 * w))
    p.offset = Vector((0, 0, -0.08))
    return p


def grab(t):
    # a grab: knees tucked up, the right hand reaching down to the board's edge, the left arm up for style
    s = math.sin(2 * math.pi * t)
    p = Pose(B)
    _skater(p, 1.3, 1.9)
    p.rel("spine", (X, 0.4))
    p.rel("upper_arm.R", (X, -0.7), (Y, 0.2)); p.rel("forearm.R", (X, -0.5))
    p.rel("upper_arm.L", (Y, -1.4 - 0.1 * s)); p.rel("forearm.L", (Y, -0.3))
    p.offset = Vector((0, 0, 0.02))
    return p


def bail(t):
    # a bail: stumbles, arms flailing forward, and down onto hands and knees (a soft, kid-friendly fall)
    e = _ease(t / 0.7); f = math.sin(2 * math.pi * 3 * t) * (1 - e)
    p = Pose(B)
    p.rel("hips", (X, 0.7 * e))
    p.rel("spine", (X, 0.2 * e))
    p.rel("upper_arm.L", (X, -1.4 * e - 0.6 * f), (Y, -0.4 * (1 - e)))
    p.rel("upper_arm.R", (X, -1.4 * e + 0.6 * f), (Y, 0.4 * (1 - e)))
    p.rel("forearm.L", (X, -0.3)); p.rel("forearm.R", (X, -0.3))
    p.rel("thigh.L", (X, -0.6 * e - 0.3 * f)); p.rel("shin.L", (X, 1.3 * e))
    p.rel("thigh.R", (X, -0.2 * e + 0.3 * f)); p.rel("shin.R", (X, 1.1 * e))
    p.rel("head", (X, -0.5 * e))
    p.offset = Vector((0, -0.08 * e, -0.2 * e))
    return p


FN = {"dance": (40, dance), "sass": (60, sass), "cheer": (30, cheer), "sit": (90, sit), "float": (60, float_),
      "idle_look": (150, idle_look), "wall_slide": (30, wall_slide), "climb": (40, climb), "ledge_hang": (60, ledge_hang),
      "glide": (60, glide), "dive": (30, dive), "sleep": (120, sleep), "push": (36, push), "ollie": (30, ollie),
      "grind": (40, grind), "grab": (30, grab), "bail": (36, bail)}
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
