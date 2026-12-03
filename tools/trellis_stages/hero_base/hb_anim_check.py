# Every clip on hero_base checked for tearing with the body sliders at 0 and at full (girl 1 + build 1, and build -1):
# the 95th percentile and the worst edge stretch over the clip, each against its own rest shape. Also the ground speed
# each on-the-spot step clip expects (how fast a planted foot slides back under the hips), so the game can move the
# hero at that speed and the feet don't skate.   blender -b <blend> --python hb_anim_check.py -- <clips> <out json>
import bpy, sys, json, numpy as np
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import hb_lib as L
a = sys.argv[sys.argv.index("--") + 1:]
CLIPS, OUT = a[0].split(","), a[1]
STEPS = {"walk", "run", "sprint", "crouch_walk", "aim_run"}
ob, rig = L.objs()
E, ep = L.edge_parts(ob)
kb = ob.data.shape_keys.key_blocks
sc = bpy.context.scene
fps = sc.render.fps / sc.render.fps_base


def setk(v):
    for k in kb[1:]:
        k.value = v.get(k.name, 0.0)


def play(act):
    rig.animation_data.action = act
    try:
        rig.animation_data.action_slot = act.slots[0]
    except Exception:
        pass


for tr in rig.animation_data.nla_tracks:
    tr.mute = True
res = {}
for c in CLIPS:
    act = bpy.data.actions[c]
    f0, f1 = (int(round(x)) for x in act.frame_range)
    out = {}
    for label, v in (("plain", {}), ("girl+build", {"girl": 1, "build": 1}), ("build-1", {"build": -1})):
        setk(v)
        rig.animation_data.action = None
        L.set_pose(rig, None)
        c0 = L.coords(ob)
        L0 = np.linalg.norm(c0[E[:, 0]] - c0[E[:, 1]], axis=1) + 1e-6
        play(act)
        p95, mx = 0.0, 0.0
        for f in range(f0, f1 + 1, 2):
            sc.frame_set(f)
            cc = L.coords(ob)
            Lf = np.linalg.norm(cc[E[:, 0]] - cc[E[:, 1]], axis=1) + 1e-6
            r = np.maximum(Lf / L0, L0 / Lf)
            p95, mx = max(p95, float(np.percentile(r, 95))), max(mx, float(r.max()))
        out[label] = [round(p95, 2), round(mx, 1)]
    setk({})
    if c in STEPS:
        play(act)
        sp = []
        for side in ("L", "R"):
            pb = rig.pose.bones["foot." + side]
            P = []
            for f in range(f0, f1 + 1):
                sc.frame_set(f)
                P.append(np.array((rig.matrix_world @ pb.tail)[:]))
            P = np.array(P)
            low = P[:, 2] < P[:, 2].min() + 0.015        # the frames the foot is down
            v = -np.diff(P[:, 1]) * fps                   # backward slide of the foot (front is -y, so +y is back)
            down = low[1:] & low[:-1]
            if down.any():
                sp.append(float(np.median(v[down])))
        out["speed_m_s"] = round(float(np.mean(sp)), 2) if sp else None
    res[c] = out
    print("CHECK", c, out)
rig.animation_data.action = None
json.dump(res, open(OUT, "w"), indent=1)
