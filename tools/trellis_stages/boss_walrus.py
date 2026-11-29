# Tuskwinter's own moves on his rig_quad.py rig (trial boss, Nov 29 2026): a heavy, grumpy idle and the wind-up of his
# belly-flop (boss_tell.gd's "jump" tell: squash down low and shiver, then heave up and slam down), so the fight's
# tells can play on the model instead of squashing it from outside.
#   blender -b <rigged.blend> --python boss_walrus.py -- <out.blend>
import bpy, sys, math
from pathlib import Path
from mathutils import Vector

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
H = max(v[1][2] for v in B.values())


def flippers(p, lift, spread=0.0):
    for side, s in (("L", 1), ("R", -1)):
        p.rel(f"upper_front.{side}", (X, -lift), (Y, s * spread))
        p.rel(f"lower_front.{side}", (X, 0.5 * lift))


def idle(t):
    # slow heavy breaths, a grumpy look round, a flipper tapping impatiently
    ph = 2 * math.pi * t
    p = Pose(B)
    p.rel("chest", (X, -0.03 * math.sin(ph)))
    p.rel("neck", (X, 0.04 * math.sin(ph)), (Z, 0.12 * math.sin(ph / 1.0 + 0.5)))
    p.rel("head", (X, -0.03 * math.sin(ph)), (Z, 0.08 * math.sin(ph + 1.2)))
    tap = max(0.0, math.sin(4 * ph)) * 0.25
    p.rel("upper_front.L", (X, -tap))
    p.offset = Vector((0, 0, 0.012 * H * math.sin(ph)))
    return p


def windup(t):
    # 0 to 0.55: squash down low, shivering, flippers drawn back; 0.55 to 0.75: heave up and rear back, tusks high;
    # 0.75 to 1: slam down onto his belly and bounce
    p = Pose(B)
    shiver = 0.025 * math.sin(40 * math.pi * t) if t < 0.55 else 0.0
    if t < 0.55:
        k = math.sin(0.5 * math.pi * t / 0.55)
        p.rel("hips", (X, 0.0), (Z, shiver))
        p.rel("chest", (X, 0.1 * k))
        p.rel("neck", (X, 0.12 * k))
        p.rel("head", (X, -0.1 * k + shiver))
        flippers(p, -0.15 * k, 0.1 * k)
        p.offset = Vector((0, 0, -0.06 * H * k))
    elif t < 0.75:
        k = (t - 0.55) / 0.2
        e = k * k * (3 - 2 * k)
        p.rel("chest", (X, 0.1 - 0.35 * e))
        p.rel("neck", (X, 0.12 - 0.3 * e))
        p.rel("head", (X, -0.1 - 0.2 * e))
        flippers(p, -0.15 + 0.45 * e, 0.1 + 0.15 * e)
        p.offset = Vector((0, 0, (-0.06 + 0.12 * e) * H))
    else:
        k = (t - 0.75) / 0.25
        drop = 1.0 - min(1.0, k * 2.5)
        bounce = 0.03 * math.sin(math.pi * min(1.0, max(0.0, (k - 0.4) / 0.6)))
        p.rel("chest", (X, -0.25 * drop + 0.08 * (1 - drop)))
        p.rel("neck", (X, -0.18 * drop))
        p.rel("head", (X, -0.3 * drop))
        flippers(p, 0.3 * drop - 0.1 * (1 - drop), 0.25 * drop + 0.2 * (1 - drop))
        p.offset = Vector((0, 0, (0.06 * drop - 0.05 * (1 - drop) + bounce) * H))
    return p


for name, frames, fn in (("idle", 90, idle), ("windup", 54, windup)):
    if name in bpy.data.actions:
        bpy.data.actions.remove(bpy.data.actions[name])
    for tr in list(rig.animation_data.nla_tracks) if rig.animation_data else []:
        if tr.name == name:
            rig.animation_data.nla_tracks.remove(tr)
    CK.make_action(rig, name, frames, fn)
    print("WALRUS made", name)
CK.rest_pose(rig)
rig.data.pose_position = "POSE"
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("WALRUS done", OUT)
