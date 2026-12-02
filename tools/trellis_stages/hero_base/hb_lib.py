# Shared helpers for the hero_base master (Blender): pose test like rig.py's, weights as arrays, neighbours.
import bpy, sys, numpy as np
from mathutils import Matrix, Vector
sys.path.insert(0, "C:/Users/hggru/Game_dev/Platformer 1/tools")
from char_kit import Pose, X, Y, Z   # noqa
POSES = {
    "arms_forward": {"upper_arm.L": (X, -1.2), "upper_arm.R": (X, -1.2)},
    "arms_out": {"upper_arm.L": (Y, -1.2), "upper_arm.R": (Y, 1.2)},
    "elbows_bent": {"forearm.L": (X, -1.4), "forearm.R": (X, -1.4)},
    "head_turn": {"head": (Z, 0.8)},
    "big_step": {"thigh.L": (X, -0.8), "thigh.R": (X, 0.5), "shin.R": (X, 0.7)},
    "crouch": {"thigh.L": (X, -1.0), "thigh.R": (X, -1.0), "shin.L": (X, 1.6), "shin.R": (X, 1.6)},
}
def objs():
    ob = next(o for o in bpy.data.objects if o.type == "MESH")
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    return ob, rig
def bones(rig):
    return {b.name: (tuple(b.head_local), tuple(b.tail_local), b.parent.name if b.parent else None) for b in rig.data.bones}
def set_pose(rig, spec):
    if rig.animation_data: rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    if not spec:
        bpy.context.view_layer.update(); return
    P = Pose(bones(rig))
    for k, v in spec.items(): P.rel(k, v)
    order = []
    def walk(b):
        order.append(b)
        for c in b.children: walk(c)
    for b in rig.data.bones:
        if b.parent is None: walk(b)
    for b in order:
        pb = rig.pose.bones[b.name]
        R = P.abs(b.name)
        M = Matrix.Translation(P.head(b.name)) @ (R @ b.matrix_local.to_3x3()).to_4x4()
        pb.matrix = M
        bpy.context.view_layer.update()
def coords(ob):
    dg = bpy.context.evaluated_depsgraph_get(); dg.update()
    e = ob.evaluated_get(dg); m = e.to_mesh()
    c = np.empty(len(m.vertices) * 3); m.vertices.foreach_get("co", c); e.to_mesh_clear()
    return c.reshape(-1, 3)
def edge_parts(ob):
    me = ob.data; part = {}
    for p in me.polygons:
        for ek in p.edge_keys: part.setdefault(ek, p.material_index)
    E = np.array([e.vertices[:] for e in me.edges]); ep = np.array([part.get(tuple(sorted(e)), 0) for e in E])
    return E, ep
def posetest(ob, rig, label=""):
    E, ep = edge_parts(ob); names = [s.material.name for s in ob.material_slots]
    set_pose(rig, None); c0 = coords(ob); L0 = np.linalg.norm(c0[E[:, 0]] - c0[E[:, 1]], axis=1) + 1e-6
    rep = {}
    for nm, sp in POSES.items():
        set_pose(rig, sp); c = coords(ob); L = np.linalg.norm(c[E[:, 0]] - c[E[:, 1]], axis=1) + 1e-6
        r = np.maximum(L / L0, L0 / L)
        rep[nm] = {names[k]: [round(float(np.percentile(r[ep == k], 95)), 2), round(float(r[ep == k].max()), 2)] for k in range(len(names)) if (ep == k).any()}
    set_pose(rig, None)
    for nm, per in rep.items():
        print("POSE", label, nm, per)
    return rep
def neighbours(ob):
    E = np.array([e.vertices[:] for e in ob.data.edges]); n = len(ob.data.vertices)
    ia = np.concatenate([E[:, 0], E[:, 1]]); ib = np.concatenate([E[:, 1], E[:, 0]])
    deg = np.maximum(np.bincount(ia, minlength=n), 1).astype(float)
    return ia, ib, deg
def get_w(ob, names):
    gi = {ob.vertex_groups[nm].index: j for j, nm in enumerate(names)}
    W = np.zeros((len(ob.data.vertices), len(names)))
    for v in ob.data.vertices:
        for g in v.groups:
            if g.group in gi: W[v.index, gi[g.group]] = g.weight
    return W
def set_w(ob, names, W, mask):
    for j, nm in enumerate(names):
        g = ob.vertex_groups[nm]
        idx = np.nonzero(mask)[0]
        g.remove(idx.tolist())
        for i in idx:
            if W[i, j] > 1e-4: g.add([int(i)], float(W[i, j]), "REPLACE")
def smooth_field(F, mask, ia, ib, deg, iters, fixed=None):
    F = F.copy()
    for _ in range(iters):
        s = np.stack([np.bincount(ia, F[ib, k], minlength=len(F)) for k in range(F.shape[1])], 1) / deg[:, None]
        F[mask] = s[mask]
    return F
