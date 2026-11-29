# Rook on all fours with Rex's legs (Nov 29 2026, Hayden: "I want him on all fours like Rex"; then he picked the
# husky's walk and the Muybridge trot and gallop for Rex). Rook is a boy, Dash's twin, so his new body is built and
# rigged standing (rig.py's two-legged rig: a standing picture builds and rigs cleanly, and a boy's long arms and
# short legs don't fit a dog's skeleton). Every move of his is then on all fours, like the old Rook (build_rook.py):
# palms and soles on the ground, his body tipped forward from the hips until his hands reach it, head tipped back up
# to look ahead. His hands are his front paws and his feet his back paws, and they step with Rex's gaits:
#   walk  4 beats, lateral sequence (left foot, left hand, right foot, right hand, a quarter apart)
#   trot  diagonal pairs (left hand with right foot)
#   run   rotary gallop (both feet, then both hands; his back curls and stretches)
# Paws on the ground stay put (two-bone IK), the body bobs and rolls onto the paws that are down, his head nods.
# Also idle (panting, head tilting), bark (the game plays its woof at 0.07 s and 0.42 s, like the old Rook), skate
# (on his four-paw skates), jump and fall. The standing rig's own actions are replaced.
#   blender -b <rigged.blend> --python quad_boy.py -- <out.blend>
import bpy, sys, math
from pathlib import Path
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
sys.path.insert(0, str(Path("C:/Users/hggru/Game_dev/Platformer 1/tools")))
import char_kit as CK                      # noqa: E402
from char_kit import Pose, X, Y, Z         # noqa: E402

rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
rig.data.pose_position = "REST"
mw = rig.matrix_world
B = {b.name: (tuple(mw @ b.head_local), tuple(mw @ b.tail_local), b.parent.name if b.parent else None)
     for b in rig.data.bones}
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"


def V(bone, end=0):
    return Vector(B[bone][end])


def length(*bones):
    return sum((V(b, 1) - V(b, 0)).length for b in bones)


ARM = length("upper_arm.L", "forearm.L")
LEGL = length("thigh.L", "shin.L")
ANKLE_Z = V("shin.L", 1).z                 # feet flat, as standing
WRIST_Z = 0.045                            # palms flat on the ground
HIP_Z = ANKLE_Z + 0.9 * LEGL               # legs a little bent
SHOULDER_Z = WRIST_Z + 0.86 * ARM          # arms a little bent
TORSO = (V("upper_arm.L") - V("thigh.L")).length
PITCH = math.acos(max(-1.0, min(1.0, (SHOULDER_Z - HIP_Z) / TORSO)))
LEG = min(ARM, LEGL)                       # the shorter limb sets the stride
print("BOY arm", round(ARM, 3), "leg", round(LEGL, 3), "torso", round(TORSO, 3), "pitch", round(math.degrees(PITCH), 1))

FRONT = {"L": ("upper_arm.L", "forearm.L", "hand.L"), "R": ("upper_arm.R", "forearm.R", "hand.R")}
BACK = {"L": ("thigh.L", "shin.L", "foot.L"), "R": ("thigh.R", "shin.R", "foot.R")}


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def step(t, touch, duty, stride, lift):
    """(forward offset along -Y is negative, height, on the ground?, swing progress) for one paw."""
    u = (t - touch) % 1.0
    if u < duty:
        return stride * (u / duty - 0.5), 0.0, True, 0.0
    s = (u - duty) / (1.0 - duty)
    e = smooth(s)
    return stride * (0.5 - e), lift * math.sin(math.pi * s), False, s


def all_fours(t=0.0, gait=None, flex=0.0, bend=0.0, roll=0.0, bob=0.0, nod=0.0, tilt=0.0, lift_front=0.0,
              reach=0.0):
    """gait: (touch times {LF, RF, LH, RH}, duty, stride, lift) or None to stand on all fours."""
    p = Pose(B)
    p.rel("hips", (X, PITCH - flex - lift_front), (Y, roll), (Z, bend))
    p.rel("spine", (X, 0.5 * flex), (Z, -bend))
    p.rel("chest", (X, 0.5 * flex), (Z, -bend))
    p.rel("head", (X, -(PITCH + 0.1) + nod + lift_front), (Y, tilt))              # looking ahead
    hip = p.head("thigh.L")
    p.offset = Vector((0, -hip.y + V("thigh.L").y, HIP_Z + bob - hip.z))
    for side, s in (("L", 1), ("R", -1)):
        up, low, hand = FRONT[side]
        sh = p.head(up)
        k = ("LF" if side == "L" else "RF")
        dy, dz, down, sw = step(t, gait[0][k], gait[1], gait[2], gait[3] * 1.3) if gait else (0.0, 0.0, True, 0.0)
        wrist = Vector((sh.x + 0.03 * s, sh.y - 0.02 + dy - reach, WRIST_Z + dz))
        p.ik(up, low, wrist, Vector((0.25 * s, 1, 0)))                       # elbows point back
        p.aim(hand, Vector((0.12 * s, -1, -0.1 - 1.5 * dz / max(LEG, 1e-3))))  # palm flat, fingers forward
        up, low, foot = BACK[side]
        k = ("LH" if side == "L" else "RH")
        dy, dz, down, sw = step(t, gait[0][k], gait[1], gait[2], gait[3]) if gait else (0.0, 0.0, True, 0.0)
        ankle = Vector((V(low, 1).x, V(up).y + 0.03 + dy + reach, ANKLE_Z + dz))
        p.ik(up, low, ankle, Vector((0, -1, 0.2)))                           # knees forward
        p.set_abs(foot, Matrix.Rotation(-0.9 * math.sin(math.pi * sw), 3, "X"))   # flat; toes drop when lifted
    return p


W = ({"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75}, 0.66, 0.75 * LEG, 0.2 * LEG)
T = ({"LF": 0.0, "RH": 0.0, "RF": 0.5, "LH": 0.5}, 0.47, 0.9 * LEG, 0.25 * LEG)
G = ({"LH": 0.0, "RH": 0.09, "RF": 0.42, "LF": 0.52}, 0.26, 1.2 * LEG, 0.3 * LEG)


def idle(t):
    ph = 2 * math.pi * t
    return all_fours(bob=0.006 * math.sin(4 * ph), flex=0.015 * math.sin(4 * ph), tilt=0.16 * math.sin(ph),
                     nod=0.05 * math.sin(ph + 1.0))


def walk(t):
    ph = 2 * math.pi * t
    return all_fours(t, W, bend=0.05 * math.sin(ph), roll=0.04 * math.sin(ph),
                     bob=0.01 * LEG * math.cos(2 * ph), nod=0.05 * math.cos(2 * ph - math.pi / 2))


def trot(t):
    ph = 2 * math.pi * t
    b = math.cos(4 * math.pi * (t - T[1] / 2))
    return all_fours(t, T, bend=0.03 * math.sin(ph), roll=0.04 * math.sin(ph), bob=-0.03 * LEG * b, nod=0.04 * b)


def run(t):
    c = math.cos(2 * math.pi * (t - 0.85))
    float_up = max(max(0.0, math.cos(2 * math.pi * (t - 0.85))) ** 4, 0.7 * max(0.0, math.cos(2 * math.pi * (t - 0.35))) ** 6)
    return all_fours(t, G, flex=0.2 * c, bob=0.08 * LEG * float_up, nod=0.1 * math.cos(2 * math.pi * (t - 0.5)))


def bark(t):
    b = sum(math.exp(-((t - c) / 0.06) ** 2) for c in (0.1, 0.45))
    return all_fours(lift_front=0.08 * b, nod=-0.35 * b, bob=0.01 * b)


def skate(t):
    # on his four-paw skates: a low glide, pushing off with one foot then the other
    ph = 2 * math.pi * t
    s = math.sin(ph)
    return all_fours(bend=0.05 * s, roll=0.06 * s, bob=-0.02 - 0.01 * abs(s), nod=-0.05, reach=0.02 * s)


def jump(t):
    s = math.sin(2 * math.pi * t)
    return all_fours(flex=-0.12, bob=0.02 * s, nod=-0.1, reach=0.08)


def fall(t):
    s = math.sin(2 * math.pi * t)
    return all_fours(roll=0.2 * s, tilt=0.3 * s, nod=-0.2, bob=0.03 * s, reach=-0.03)


for ac in list(bpy.data.actions):
    bpy.data.actions.remove(ac)
if rig.animation_data:
    for tr in list(rig.animation_data.nla_tracks):
        rig.animation_data.nla_tracks.remove(tr)
for name, frames, fn in (("idle", 60, idle), ("walk", 24, walk), ("trot", 18, trot), ("run", 14, run),
                         ("bark", 30, bark), ("skate", 36, skate), ("jump", 24, jump), ("fall", 24, fall)):
    CK.make_action(rig, name, frames, fn)
    print("BOY made", name)
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("BOY done", OUT)
