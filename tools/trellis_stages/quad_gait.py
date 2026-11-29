# Better four-legged walk, trot and run for a rig_quad.py dog (Rex, Nov 29 2026: Hayden wasn't happy with Rex's
# animation, and wants Rook on all fours like him). rig_quad.py swung each leg back and forth on a sine, so the paws
# slid over the ground and every gait was really the same trot. Here each paw has its own footfall time, taken from
# Eadweard Muybridge's photographs of walking, trotting and galloping dogs ("Animal Locomotion", 1887, public domain):
#   walk  (4 beats, lateral sequence): left hind, left fore, right hind, right fore, a quarter cycle apart; each paw
#         on the ground about two-thirds of the time, so two or three paws are always down.
#   trot  (2 beats, diagonal pairs): left fore with right hind, then right fore with left hind; each pair down a bit
#         under half the time, so there's a short moment with no paws down.
#   run   (rotary gallop): both hind paws close together, then both front paws, each down about a quarter of the time;
#         the back curls up as the hind paws reach under, and stretches out as the front paws reach forward, with
#         the body floating while it's curled.
# A paw on the ground stays put on it (it slides back under the body at exactly the speed the body moves, so in the
# game, moving at the gait's speed, it doesn't slip). In the air it lifts and swings forward. The legs reach the
# paws by two-bone IK (char_kit's Pose.ik), knees and hocks bending the way a dog's do. The back flexes, the body
# bobs and rolls onto the paws that are down, the head nods, the tail swings against the body.
#   blender -b <rigged.blend> --python quad_gait.py -- <out.blend>
# Replaces the rig's "walk" and "run" and adds "trot". Prints each gait's speed (m/s) for the game.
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

LEGS = {"LF": ("upper_front.L", "lower_front.L", "paw_front.L"), "RF": ("upper_front.R", "lower_front.R", "paw_front.R"),
        "LH": ("thigh.L", "shin.L", "paw_back.L"), "RH": ("thigh.R", "shin.R", "paw_back.R")}
ANKLE = {k: Vector(B[v[1]][1]) for k, v in LEGS.items()}          # where each paw's ankle rests
REACH = {k: (Vector(B[v[0]][1]) - Vector(B[v[0]][0])).length + (Vector(B[v[1]][1]) - Vector(B[v[1]][0])).length
         for k, v in LEGS.items()}
HIP = {k: Vector(B[v[0]][0]) for k, v in LEGS.items()}
LEG = min((HIP[k] - ANKLE[k]).length for k in LEGS)                 # rest height of the shortest leg
print("GAIT leg", round(LEG, 3), "reach", {k: round(v, 3) for k, v in REACH.items()})


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def crouch_for(stride):
    """How far the body must sink so the legs can reach a paw half a stride ahead or behind (a dog's legs stay
    a little bent while it moves)."""
    need = 0.0
    for k in LEGS:
        h = HIP[k].z - ANKLE[k].z
        r = REACH[k] * 0.97
        far = math.sqrt(max(0.0, r * r - (stride / 2) ** 2))
        need = max(need, h - far)
    return need + 0.02 * LEG


def paw_target(k, t, touch, duty, stride, lift):
    """Where leg k's ankle is at time t (0..1) and whether it's on the ground: down from 'touch' for 'duty' of the
    cycle, moving back under the body; then up and forward again."""
    u = (t - touch) % 1.0
    rest = ANKLE[k]
    if u < duty:
        return Vector((rest.x, rest.y + stride * (u / duty - 0.5), rest.z)), True, 0.0
    s = (u - duty) / (1.0 - duty)
    e = smooth(s)
    y = rest.y + stride * (0.5 - e) - 0.06 * stride * math.sin(math.pi * e)   # a little reach at the end
    z = rest.z + lift * math.sin(math.pi * min(1.0, s * 1.15)) ** 0.8
    return Vector((rest.x, y, z)), False, s


def gait(t, touch, duty, stride, lift, body, front_lift=1.0):
    p = Pose(B)
    body(p, t)
    for k, (up, low, paw) in LEGS.items():
        tgt, down, s = paw_target(k, t, touch[k], duty, stride, lift * (front_lift if k.endswith("F") else 1.0))
        front = k.endswith("F")
        pole = Vector((0, 1, 0)) if front else Vector((0, -1, 0))       # elbows bend back, stifles forward
        p.ik(up, low, tgt, pole)
        if down:
            p.set_abs(paw, Matrix.Identity(3))                          # flat on the ground
        else:
            curl = (1.1 if front else 0.6) * math.sin(math.pi * s)      # toes fold under as the paw swings
            p.set_abs(paw, Matrix.Rotation(curl, 3, "X"))
    return p


def spine(p, flex=0.0, bend=0.0, roll=0.0):
    """flex > 0 curls the back up (hips and chest tip down at both ends), bend turns it sideways."""
    p.rel("hips", (X, -flex), (Z, bend), (Y, roll))
    p.rel("chest", (X, 2 * flex), (Z, -2 * bend))


def neck_head(p, nod, turn=0.0):
    p.rel("neck", (X, nod))
    p.rel("head", (X, -0.6 * nod), (Z, turn))                          # the head stays nearly level


def tail(p, up, sway, curl):
    if "tail1" in B:
        p.rel("tail1", (X, up), (Z, sway))
        p.rel("tail2", (Z, curl))


GAITS = {}

# walk: lateral sequence, 4 beats
W_T, W_DUTY = 24, 0.66
W_STRIDE = 0.75 * LEG
W_TOUCH = {"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75}
W_C = crouch_for(W_STRIDE)


def walk(t):
    ph = 2 * math.pi * t

    def body(p, t):
        spine(p, flex=0.01 * math.cos(2 * ph), bend=0.05 * math.sin(ph), roll=0.03 * math.sin(ph))
        neck_head(p, 0.05 * math.cos(2 * ph - 2 * math.pi * 0.25), turn=0.03 * math.sin(ph))
        tail(p, 0.15, 0.22 * math.sin(ph + 1.2), 0.25 * math.sin(ph + 0.4))
        p.offset = Vector((0.006 * LEG * math.sin(ph), 0, -W_C + 0.012 * LEG * math.cos(2 * ph)))
    return gait(t, W_TOUCH, W_DUTY, W_STRIDE, 0.2 * LEG, body)


GAITS["walk"] = (W_T, walk, W_STRIDE / (W_DUTY * W_T / 30))

# trot: diagonal pairs, 2 beats
T_T, T_DUTY = 18, 0.47
T_STRIDE = 0.9 * LEG
T_TOUCH = {"LF": 0.0, "RH": 0.0, "RF": 0.5, "LH": 0.5}
T_C = crouch_for(T_STRIDE)


def trot(t):
    ph = 2 * math.pi * t

    def body(p, t):
        mid = T_DUTY / 2
        bob = math.cos(4 * math.pi * (t - mid))          # lowest in the middle of each pair's stance
        spine(p, flex=0.015 * bob, bend=0.03 * math.sin(ph), roll=0.035 * math.sin(ph))
        neck_head(p, 0.04 * bob)
        tail(p, 0.05, 0.28 * math.sin(ph + 1.4), 0.3 * math.sin(ph + 0.6))   # Muybridge's trotting dog carries it low
        p.offset = Vector((0.004 * LEG * math.sin(ph), 0, -T_C - 0.03 * LEG * bob))
    return gait(t, T_TOUCH, T_DUTY, T_STRIDE, 0.22 * LEG, body)


GAITS["trot"] = (T_T, trot, T_STRIDE / (T_DUTY * T_T / 30))

# run: rotary gallop
G_T, G_DUTY = 14, 0.26
G_STRIDE = 1.25 * LEG
G_TOUCH = {"LH": 0.0, "RH": 0.09, "RF": 0.42, "LF": 0.52}
G_C = crouch_for(G_STRIDE)


def run(t):
    ph = 2 * math.pi * t

    def body(p, t):
        # Muybridge's plate 709: stretched right out in the float after the hind paws push off (t ~ 0.33), curled
        # tight in the float after the front paws (t ~ 0.85), with the hind paws reaching under the chest
        c = math.cos(2 * math.pi * (t - 0.85))
        spine(p, flex=0.22 * c, roll=0.02 * math.sin(ph))
        neck_head(p, 0.12 * math.cos(2 * math.pi * (t - 0.5)))
        tail(p, 0.35 - 0.15 * c, 0.12 * math.sin(ph), 0.2 * math.sin(ph + 1.0))
        float_up = max(max(0.0, math.cos(2 * math.pi * (t - 0.85))) ** 4,           # the gathered float
                       0.7 * max(0.0, math.cos(2 * math.pi * (t - 0.35))) ** 6)     # and the stretched one
        p.offset = Vector((0, 0, -G_C + 0.09 * LEG * float_up))
    return gait(t, G_TOUCH, G_DUTY, G_STRIDE, 0.3 * LEG, body, front_lift=1.5)   # fronts fold right up


GAITS["run"] = (G_T, run, G_STRIDE / (G_DUTY * G_T / 30))

for name, (frames, fn, speed) in GAITS.items():
    if name in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[name])
    if rig.animation_data:
        for tr in list(rig.animation_data.nla_tracks):
            if tr.name == name:
                rig.animation_data.nla_tracks.remove(tr)
    CK.make_action(rig, name, frames, fn)
    bpy.data.actions[name]["speed"] = speed
    print("GAIT", name, frames, "frames,", round(speed, 2), "m/s")
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("GAIT done", OUT)
