# Stages c and e of tools/trellis_character.py: stands a TRELLIS character up (game height, feet on the ground,
# texture untouched), checks they're square, rigs them with the friends' bone names and gives them idle and walk.
#   blender -b --python rig.py -- <trellis.glb> <character json> <out dir>
# The joints are where front.png has them (the picture TRELLIS built the character from: the json's "rig"), set in the
# middle of the body's thickness there. Weights: Blender's automatic (heat) weights, or by distance if those fail.
# The objects keep the names "Nina" and "NinaRig" for every character (render_walk.py looks for them).
import bpy, sys, math
from pathlib import Path
from mathutils import Vector, Matrix
sys.path.insert(0, "C:/Users/hggru/Game_dev/pf1-ai-rebuild/tools")
import char_kit as K                                     # noqa: E402
from char_kit import Pose, X, Y, Z, make_action, build_rig, rest_pose, seg_dist   # noqa: E402

import json
A = sys.argv[sys.argv.index("--") + 1:]
SRC, CFG, OUT = A[0], json.load(open(A[1])), A[2]
R = CFG["rig"]                     # "box": the character's box in front.png; "joints": picture pixels per joint
HEIGHT = CFG.get("height", 1.45)
# The TRELLIS model as it came: joined, stood up at 1.45 m on the ground, centred; its texture is left alone.
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in bpy.context.scene.objects:
    o.select_set(o.type == "MESH")
bpy.context.view_layer.objects.active = ms[0]
for o in ms:
    mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
if len(ms) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
# Only the colour texture comes along: a generator's own metal/roughness map (Pixal3D's, used as it comes when the
# colours aren't projected, Thistle Nov 30 2026) is laid out on its own UVs, so after the remesh it lands scrambled.
for m in ob.data.materials:
    if m and m.use_nodes:
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                for k in ("Metallic", "Roughness"):
                    for ln in list(n.inputs[k].links):
                        m.node_tree.links.remove(ln)
                n.inputs["Metallic"].default_value = 0.0
                n.inputs["Roughness"].default_value = 0.5         # as the projected ones come out
for o in [o for o in bpy.context.scene.objects if o.type != "MESH"]:
    bpy.data.objects.remove(o)
# Turned to face the camera (-Y): the generator says how much in trellis.json ("yaw"); older runs without it are
# local TRELLIS.2 (faces +X, -90) or the online TRELLIS (faces the camera already)
info = Path(SRC).with_name("trellis.json")
yaw = None
HEAD_TWIST = 0.0
meta = json.load(open(info)) if info.exists() else {}
# Which way is she facing? TRELLIS.2 doesn't always hand models back the same way round, so look for the eyes: the
# whitest bits of texture in the top quarter of the model (eye whites), and turn her so they face the camera (-Y),
# to the nearest quarter turn. Falls back to the generator's own note when no eyes are found.
try:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import parts_lib as _PL                                          # noqa: E402
    import numpy as _np                                              # noqa: E402
    _col = _PL.face_colours(ob)
    _cen = _np.array([(ob.matrix_world @ p_.center)[:] for p_ in ob.data.polygons])
    _top = _cen[:, 2] > _cen[:, 2].min() + 0.75 * (_cen[:, 2].max() - _cen[:, 2].min())
    # an eye white sits right beside a dark pupil; white hair shine or a white collar doesn't. The whites can be dull
    # where the generator baked shading in, so try a few brightness levels, brightest first.
    _span = _cen[:, 2].max() - _cen[:, 2].min()
    _dark = _top & (_col.max(1) < 60)
    _kd = None
    if _dark.any():
        from mathutils.kdtree import KDTree as _KD
        _kd = _KD(int(_dark.sum()))
        for _i, _c in enumerate(_cen[_dark]):
            _kd.insert(_c, _i)
        _kd.balance()
    for _t in (225, 200, 180):
        _white = _top & (_col.min(1) > _t)
        if _kd is not None and _white.any():
            _near = _np.array([_kd.find(c)[2] < 0.03 * _span for c in _cen[_white]])
            _w = _np.where(_white)[0][_near]
            _white = _np.zeros(len(_cen), bool)
            _white[_w] = True
        if _white.sum() >= 12:
            break
    if _white.sum() >= 12:
        _mid = _cen[_top][:, :2].mean(0)
        _d = _cen[_white][:, :2].mean(0) - _mid
        _ang = math.degrees(math.atan2(_d[1], _d[0]))            # facing direction in the ground plane
        yaw = round((-90 - _ang) / 90) * 90                      # turn it to -90 degrees (-Y), to a quarter turn
        # then square her up exactly: the line between her eyes and the line between her feet should both run
        # left-right. Each is the main direction of those points in the ground plane (after the quarter turn).
        _R = _np.array([[math.cos(math.radians(yaw)), -math.sin(math.radians(yaw))],
                        [math.sin(math.radians(yaw)), math.cos(math.radians(yaw))]])

        def _axis_angle(pts):
            q = pts @ _R.T
            q = q - q.mean(0)
            w_, v_ = _np.linalg.eigh(q.T @ q)
            ax = v_[:, -1]
            if ax[0] < 0:
                ax = -ax
            return math.degrees(math.atan2(ax[1], ax[0]))       # 0 = exactly left-right
        _eye = _axis_angle(_cen[_white][:, :2])
        _low = _cen[:, 2] < _cen[:, 2].min() + 0.08 * (_cen[:, 2].max() - _cen[:, 2].min())
        _feet = _axis_angle(_cen[_low][:, :2]) if _low.sum() > 50 else _eye
        # trust the eyes only when there are plenty of them and they roughly agree with the feet: a few stray white
        # bits (teeth, a shine) once read as a 24 degree eye line and twisted a straight head
        _eyes_ok = _white.sum() >= CFG.get("min_eye_faces", 40) and abs(_eye - _feet) < 12
        _fine = -(_eye + _feet) / 2 if _eyes_ok else -_feet
        if abs(_fine) < 35:
            yaw += _fine
        HEAD_TWIST = (_eye + (_fine if abs(_fine) < 35 else 0)) if _eyes_ok or _white.sum() >= 40 else 0.0
        print("FACING eyes found", int(_white.sum()), "faces; eye line", round(_eye, 1), "feet line",
              round(_feet, 1), "-> turning", round(yaw, 1), "(generator said", meta.get("yaw"), ")")
except Exception as e:                                              # noqa: BLE001
    print("FACING eye search failed:", e)
if yaw is None and meta:
    yaw = meta.get("yaw", -90 if "local" in meta.get("backend", "") else 0)
# a json "yaw_add" (degrees) corrects the eye search when something else up top is whiter than the eyes (Tumble,
# Nov 30 2026: the white spots on his mushroom cap turned him sideways)
if CFG.get("yaw_add"):
    yaw = (yaw or 0) + CFG["yaw_add"]
    HEAD_TWIST = 0.0
if yaw:
    ob.matrix_world = Matrix.Rotation(math.radians(yaw), 4, "Z") @ ob.matrix_world   # noqa: E501
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
ob.name = ob.data.name = "Nina"
me = ob.data
# glTF splits points along texture seams; join them back (UVs live on the corners, so the texture is unchanged)
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0002); bpy.ops.object.mode_set(mode="OBJECT")
# Pixal3D hands back a million triangles: cut to `max_faces` (default 60,000, like TRELLIS.2's) with Blender's
# collapse, which keeps the UVs, so the texture is unchanged
_mf = CFG.get("max_faces", 60000)
if len(me.polygons) > _mf * 1.2:
    _dm = ob.modifiers.new("Lighter", "DECIMATE")
    _dm.ratio = _mf / len(me.polygons)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="Lighter")
    me = ob.data
    print("LIGHTER cut to", len(me.polygons), "faces")
# Loose crumbs (a generator sometimes leaves floating flecks of hair or strap off to one side): drop any piece with
# fewer than `min_piece` (share of all points, default 0.4%) points
import bmesh                                                # noqa: E402
_bm = bmesh.new()
_bm.from_mesh(me)
_seen, _drop, _isls = set(), [], []
for _v in _bm.verts:
    if _v.index in _seen:
        continue
    _isl, _stack = [], [_v]
    _seen.add(_v.index)
    while _stack:
        _a = _stack.pop()
        _isl.append(_a)
        for _e in _a.link_edges:
            _b = _e.other_vert(_a)
            if _b.index not in _seen:
                _seen.add(_b.index)
                _stack.append(_b)
    if len(_isl) < CFG.get("min_piece", 0.004) * len(_bm.verts):
        _drop.extend(_isl)
    else:
        _isls.append(_isl)
# and slabs floating off to one side (Pixal3D sometimes leaves a flat piece half a metre away): a piece whose middle
# doesn't reach the biggest piece's box (plus 10% of her height) goes too. It used to go by the piece's middle, which
# threw away Dash's legs (Nov 28 2026): Pixal3D made them as pieces of their own under his shorts, middles below the
# body's box but their tops tucked up inside it.
if _isls:
    _big = max(_isls, key=len)
    _lo = Vector((min(v.co.x for v in _big), min(v.co.y for v in _big), min(v.co.z for v in _big)))
    _hi = Vector((max(v.co.x for v in _big), max(v.co.y for v in _big), max(v.co.z for v in _big)))
    _pad = 0.1 * (_hi.z - _lo.z)
    for _isl in _isls:
        _plo = [min(v.co[i] for v in _isl) for i in range(3)]
        _phi = [max(v.co[i] for v in _isl) for i in range(3)]
        if any(_phi[i] < _lo[i] - _pad or _plo[i] > _hi[i] + _pad for i in range(3)):
            _drop.extend(_isl)
if _drop:
    bmesh.ops.delete(_bm, geom=_drop, context="VERTS")
    _bm.to_mesh(me)
print("CRUMBS removed", len(_drop), "points")
_bm.free()
vs = [v.co for v in me.vertices]
lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
k = HEIGHT / (hi.z - lo.z)
for v in me.vertices:
    v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * k, (v.co.y - (lo.y + hi.y) / 2) * k, (v.co.z - lo.z) * k))
# Is she square? the lowest point under each foot, and the middle of her feet against the middle of her head
for side, sgn in (("R", -1), ("L", 1)):
    f = [v.co for v in me.vertices if sgn * v.co.x > 0.03 and v.co.z < 0.12]
    print("FOOT", side, "low z", round(min(c.z for c in f), 4), "front y", round(min(c.y for c in f), 3), "back y", round(max(c.y for c in f), 3), "x", round(sum(c.x for c in f) / len(f), 3))
# the top tenth of the height (it was a fixed 1.1 m, which finds nothing on a character shorter than that)
hd = [v.co for v in me.vertices if v.co.z > 0.9 * HEIGHT]
ft = [v.co for v in me.vertices if v.co.z < 0.12]
print("LEAN head mid", round(sum(c.x for c in hd)/len(hd), 3), round(sum(c.y for c in hd)/len(hd), 3), "feet mid", round(sum(c.x for c in ft)/len(ft), 3), round(sum(c.y for c in ft)/len(ft), 3))
# Parts (stage "parts"): every face sorted into the json's named parts by its texture colour and height, each part
# its own material on the same texture (so the look doesn't change). The weights below follow the parts.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import parts_lib as PL                                      # noqa: E402
import numpy as np                                          # noqa: E402
PARTS = CFG.get("parts")
part_of_face = None
if PARTS:
    part_of_face, _ = PL.classify(ob, PARTS, HEIGHT)
    PL.apply_parts(ob, PARTS, part_of_face)
    n = np.bincount(part_of_face, minlength=len(PARTS))
    print("PARTS", {p_["name"]: int(c) for p_, c in zip(PARTS, n)})
BOX = R["box"]
xs = [v.co.x for v in me.vertices]
zs = [v.co.z for v in me.vertices]
mx0, mx1, mz0, mz1 = min(xs), max(xs), min(zs), max(zs)
body_v = [v.co for v in me.vertices]


def J(px, py, r=0.05):
    """The joint at this spot of Sofi's picture: x and height from the picture, depth the middle of her body there."""
    x = mx0 + (px - BOX[0]) / (BOX[2] - BOX[0]) * (mx1 - mx0)
    z = mz0 + (BOX[3] - py) / (BOX[3] - BOX[1]) * (mz1 - mz0)
    near = [v.y for v in body_v if abs(v.x - x) < r and abs(v.z - z) < r]
    y = (min(near) + max(near)) / 2 if near else 0.0
    return Vector((x, y, z))


# The straight-on picture (pixels): her right side is on the picture's left
JP = R["joints"]
hips, spine, chest, neck = (J(*JP[k], 0.08) for k in ("hips", "spine", "chest", "neck"))
head_top = Vector((neck.x, neck.y, mz0 + (BOX[3] - JP["head_top"][1]) / (BOX[3] - BOX[1]) * (mz1 - mz0)))
def toe(a):
    return a + Vector((0, -0.09, -0.06))
B = {
    "root": ((hips.x, hips.y, 0), (hips.x, hips.y, 0.25), None),
    "hips": (hips, spine, "root"),
    "spine": (spine, chest, "hips"),
    "chest": (chest, neck, "spine"),
    "head": (neck, head_top, "chest"),
}
for s_ in ("R", "L"):
    sh, el, wr, fi = (J(*JP[f"{k}.{s_}"]) for k in ("shoulder", "elbow", "wrist", "fingers"))
    hp, kn, an = (J(*JP[f"{k}.{s_}"]) for k in ("hip", "knee", "ankle"))
    B[f"upper_arm.{s_}"] = (sh, el, "chest")
    B[f"forearm.{s_}"] = (el, wr, f"upper_arm.{s_}")
    B[f"hand.{s_}"] = (wr, fi, f"forearm.{s_}")
    B[f"thigh.{s_}"] = (hp, kn, "hips")
    B[f"shin.{s_}"] = (kn, an, f"thigh.{s_}")
    B[f"foot.{s_}"] = (an, toe(an), f"shin.{s_}")
# straight lines: the body's middle bones at one depth, each leg straight down at its hip's depth (the shoes and
# overalls stick out in front, which would lean the legs)
ty = sum(B[k][0].y for k in ("hips", "spine", "chest", "head")) / 4
for k in ("hips", "spine", "chest", "head"):
    h, t, p = B[k]; B[k] = (Vector((h.x, ty, h.z)), Vector((t.x, ty, t.z)), p)
B["root"] = (Vector((B["hips"][0].x, ty, 0)), Vector((B["hips"][0].x, ty, 0.25)), None)
for side in ("L", "R"):
    ly = B[f"thigh.{side}"][0].y
    for k in (f"thigh.{side}", f"shin.{side}"):
        h, t, p = B[k]; B[k] = (Vector((h.x, ly, h.z)), Vector((t.x, ly, t.z)), p)
    h, t, p = B[f"foot.{side}"]; B[f"foot.{side}"] = (Vector((h.x, ly, h.z)), Vector((h.x, ly - 0.09, 0.01)), p)
# Hair and bow bones (only with "secondary": true): one bone hanging down the back of the head for the hair below
# eye level, one standing in the bow. They swing on their own (baked spring motion below, and in Godot a
# SpringBoneSimulator3D on "hair" and "bow" can do it live instead).
SEC = PARTS and CFG.get("secondary", False)
if SEC:
    names_ = [p_["name"] for p_ in PARTS]
    hair_v, bow_v = set(), set()
    for p_ in me.polygons:
        nm = names_[part_of_face[p_.index]]
        if nm == "Hair":
            hair_v.update(p_.vertices)
        elif nm == "Bow":
            bow_v.update(p_.vertices)
    zc = (B["head"][0].z + B["head"][1].z) / 2 if isinstance(B["head"][0], Vector) else 0
    hz = [me.vertices[i].co for i in hair_v]
    back = max((c.y for c in hz if abs(c.z - zc) < 0.06), default=B["head"][0].y + 0.1)
    low = min((c.z for c in hz), default=zc - 0.25)
    B["hair"] = (Vector((0, back - 0.04, zc)), Vector((0, back, low + 0.02)), "head")
    if bow_v:
        bc = sum((me.vertices[i].co for i in bow_v), Vector()) / len(bow_v)
        B["bow"] = (Vector((bc.x, bc.y, bc.z - 0.03)), Vector((bc.x, bc.y, bc.z + 0.06)), "head")
    print("SECONDARY hair bone", [round(x, 3) for x in B["hair"][0]], "to", round(low, 3), "bow", "bow" in B)
B = {k: (tuple(h), tuple(t), p) for k, (h, t, p) in B.items()}
for k, (h, t, p) in B.items():
    print("BONE", k, [round(x, 3) for x in h], [round(x, 3) for x in t])
rig = build_rig("NinaRig", B)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
me = ob.data
unweighted = [v for v in me.vertices if not v.groups]
if len(unweighted) > 0.02 * len(me.vertices) or CFG.get("voxel_weights", False):
    # The heat method gave up (or the json asks for "voxel_weights": smoother across loose parts like straps) (a generated mesh has holes and loose bits). After the guide Hayden found: weight a
    # voxel-remeshed copy (one closed skin) the same way, then copy its weights onto the real mesh from the nearest
    # point of the copy's surface.
    proxy = ob.copy()
    proxy.data = ob.data.copy()
    proxy.modifiers.clear()
    for g in list(proxy.vertex_groups):
        proxy.vertex_groups.remove(g)
    bpy.context.scene.collection.objects.link(proxy)
    proxy.parent = None
    proxy.matrix_world = ob.matrix_world.copy()
    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy
    proxy.data.remesh_voxel_size = CFG.get("weight_voxel", 0.012)
    bpy.ops.object.voxel_remesh()
    proxy.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    proxy_bad = sum(1 for v in proxy.data.vertices if not v.groups)
    print("RIG heat weights failed on the mesh; voxel copy", len(proxy.data.vertices), "points,", proxy_bad, "unweighted")
    if proxy_bad < 0.02 * len(proxy.data.vertices):
        for g in list(ob.vertex_groups):
            ob.vertex_groups.remove(g)
        for g in proxy.vertex_groups:
            ob.vertex_groups.new(name=g.name)
        dt = ob.modifiers.new("WeightsFromCopy", "DATA_TRANSFER")
        dt.object = proxy
        dt.use_vert_data = True
        dt.data_types_verts = {"VGROUP_WEIGHTS"}
        dt.vert_mapping = "POLYINTERP_NEAREST"
        dt.layers_vgroup_select_src = "ALL"
        dt.layers_vgroup_select_dst = "NAME"
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        while ob.modifiers[0].name != "WeightsFromCopy":
            bpy.ops.object.modifier_move_up(modifier="WeightsFromCopy")
        bpy.ops.object.modifier_apply(modifier="WeightsFromCopy")
        bpy.data.objects.remove(proxy)
        me = ob.data
        unweighted = [v for v in me.vertices if not v.groups]
        print("RIG weights copied from the voxel copy; unweighted", len(unweighted))
    else:
        bpy.data.objects.remove(proxy)
if len(unweighted) > 0.02 * len(me.vertices):
    # still nothing usable: smooth weights by distance to each bone instead (the two nearest, blended)
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    names = [b for b in B if b != "root"]
    groups = {b: ob.vertex_groups.new(name=b) for b in names}
    for v in me.vertices:
        d = sorted((seg_dist(v.co, Vector(B[b][0]), Vector(B[b][1])), b) for b in names)[:2]
        w = [1 / max(x, 0.01) ** 4 for x, _ in d]
        tot = sum(w)
        for (x, b), wi in zip(d, w):
            groups[b].add([v.index], wi / tot, "REPLACE")
    print("RIG heat weights failed; used distance weights")
    unweighted = []
for v in unweighted:
    best = min((b for b in B if b != "root"), key=lambda b: seg_dist(v.co, Vector(B[b][0]), Vector(B[b][1])))
    (ob.vertex_groups.get(best) or ob.vertex_groups.new(name=best)).add([v.index], 1.0, "REPLACE")
print("RIG unweighted fixed", len(unweighted))
if SEC:
    # hair below eye level eases from the head onto the hair bone (all of it by 0.18 m down); the bow is all bow
    gh = ob.vertex_groups.get("hair") or ob.vertex_groups.new(name="hair")
    gb = ob.vertex_groups.get("bow") or ob.vertex_groups.new(name="bow")
    zc_ = B["hair"][0][2]
    gname = {g.index: g.name for g in ob.vertex_groups}
    kept_arm = 0

    def _seg(p, bone):
        a_, b_ = Vector(bone[0]), Vector(bone[1])
        ab = b_ - a_
        k_ = max(0.0, min(1.0, (p - a_).dot(ab) / max(ab.length_squared, 1e-9)))
        return (a_ + ab * k_ - p).length

    for vi in hair_v | bow_v:
        v = me.vertices[vi]
        w = 1.0 if vi in bow_v else min(1.0, max(0.0, (zc_ - v.co.z) / 0.18))
        if w <= 0:
            continue
        # an arm under long hair is painted hair-coloured in the front picture, so it's sorted as hair; a point
        # that's mostly an arm's stays with the arm (Heather, Nov 29 2026: her right arm followed the hair bone and
        # tore into a flat sheet when she raised it)
        # (and only close to an arm's bones: hair hanging beside an arm also has arm weight, and must still swing)
        if vi in hair_v and sum(g.weight for g in v.groups if gname[g.group].split(".")[0] in
                                ("upper_arm", "forearm", "hand")) > 0.5 and min(
                _seg(v.co, B[f"{b_}.{s_}"]) for b_ in ("upper_arm", "forearm", "hand") for s_ in ("L", "R")
                if f"{b_}.{s_}" in B) < 0.08:
            kept_arm += 1
            continue
        tgt = gb if vi in bow_v else gh
        for g in list(v.groups):
            n = gname[g.group]
            if n not in ("hair", "bow"):
                ob.vertex_groups[n].add([vi], g.weight * (1 - w), "REPLACE")
        tgt.add([vi], w, "REPLACE")
    print("SECONDARY hair points kept on their arm", kept_arm)


# Weights by rule (after the guide in Hayden's X link; only with "weight_rules": true in the json). Tested on the
# TRELLIS.2 Nina (Nov 27): the rules made stretching WORSE (straps 1.2x -> 2.4x, hair's worst spot 3x -> 21x in the pose
# test), because a TRELLIS model is one fused skin where the shirt IS the body's surface; Blender's automatic weights
# alone stayed under 1.6x on every part. They're kept for characters with a separate layer over the body (a coat,
# a cape).: a part may only follow the bones its json entry lists, so the
# overalls never follow the arms and the shirt never follows the legs; a point on the edge of two parts may follow
# the bones of either. Nothing is smoothed across parts. A point left with no allowed weight goes to its nearest
# allowed bone.
if PARTS and CFG.get("weight_rules", False):
    bone_names = [b for b in B if b != "root"]
    allowed = [None] * len(me.vertices)
    for p_ in me.polygons:
        rule = PARTS[part_of_face[p_.index]].get("bones", "all")
        ok = set(bone_names) if rule == "all" else set(rule)
        for vi in p_.vertices:
            allowed[vi] = ok if allowed[vi] is None else (allowed[vi] | ok)
    # Soften the edges: points within BLEND rings of another part may also follow that part's bones, so two
    # neighbouring points never follow completely different bones (that's what tears the texture open)
    nbr = [[] for _ in me.vertices]
    for e in me.edges:
        a_, b_ = e.vertices
        nbr[a_].append(b_)
        nbr[b_].append(a_)
    for _ in range(CFG.get("blend_rings", 3)):
        allowed = [(ok or set()).union(*[(allowed[n] or set()) for n in nbr[i]]) or None
                   for i, ok in enumerate(allowed)]
    gname = {g.index: g.name for g in ob.vertex_groups}
    groups = {b: (ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)) for b in bone_names}
    moved = 0
    for v in me.vertices:
        ok = allowed[v.index] or set(bone_names)
        ws = {gname[g.group]: g.weight for g in v.groups if gname[g.group] in groups}
        keep = {b: w for b, w in ws.items() if b in ok and w > 1e-4}
        if len(keep) != len(ws):
            moved += 1
        if not keep:
            best = min(ok, key=lambda b: seg_dist(v.co, Vector(B[b][0]), Vector(B[b][1])))
            keep = {best: 1.0}
        tot = sum(keep.values())
        for b in ws:
            if b not in keep:
                groups[b].remove([v.index])
        for b, w in keep.items():
            groups[b].add([v.index], w / tot, "REPLACE")
    print("RULES points with weights taken off a bone their part may not follow:", moved)


# Limbs stay limbs (Nov 28, Hayden: "her anatomy doesn't look natural and her stretch is also unnatural"). The voxel
# copy's weights are smooth, so on a chubby kid whose arms hang against her sides and whose chin sits on her chest, the
# arm bones pulled the shirt, straps and backpack along, and the thighs pulled the belly. A point inside the body's
# side edge (`torso_edge`, picture pixels for her right and left side below the armpit; above the armpit the edge
# eases in to `shoulder_inner` at the shoulder) gives its arm weight to the nearest body bone, over a short blend
# (`limb_blend` metres); the same for leg weight above the hip joints (`leg_fade` metres up).
TE = R.get("torso_edge")
if TE:
    def px_x(px):
        return mx0 + (px - BOX[0]) / (BOX[2] - BOX[0]) * (mx1 - mx0)

    def px_z(py):
        return mz0 + (BOX[3] - py) / (BOX[3] - BOX[1]) * (mz1 - mz0)
    SI = R.get("shoulder_inner", [TE[0] + 45, TE[1] - 45])
    arm_z, sh_z = px_z(R.get("armpit", 580)), B["upper_arm.R"][0][2]
    edges_ = {"R": (abs(px_x(TE[0])), abs(px_x(SI[0]))), "L": (abs(px_x(TE[1])), abs(px_x(SI[1])))}
    LB = CFG.get("limb_blend", 0.03)
    LF = CFG.get("leg_fade", 0.05)
    body_bones = [b for b in ("hips", "spine", "chest") if b in B]
    gname = {g.index: g.name for g in ob.vertex_groups}
    n_arm = n_leg = 0
    for v in me.vertices:
        co = v.co
        side = "L" if co.x > 0 else "R"
        e_lo, e_in = edges_[side]
        u = min(1.0, max(0.0, (co.z - arm_z) / max(1e-3, sh_z - arm_z)))
        edge = e_lo + (e_in - e_lo) * u
        a = min(1.0, max(0.0, (abs(co.x) - edge + LB / 2) / LB))
        a = a * a * (3 - 2 * a)                                     # 1 out past the edge, 0 inside the body
        hz = B["thigh." + side][0][2]
        g_ = min(1.0, max(0.0, (hz + LF - co.z) / LF))
        g_ = g_ * g_ * (3 - 2 * g_)                                 # 1 below the hip joint, 0 a few cm above
        ws = {gname[g.group]: g.weight for g in v.groups}
        moved = 0.0
        for b, w in list(ws.items()):
            k_ = None
            if b.startswith(("upper_arm.", "forearm.", "hand.")):
                k_ = a
            elif b.startswith(("thigh.", "shin.", "foot.")):
                k_ = g_
            if k_ is not None and k_ < 1.0 and w > 0:
                moved += w * (1 - k_)
                ws[b] = w * k_
        if moved > 1e-4:
            n_arm += 1
            best = min(body_bones, key=lambda b: seg_dist(co, Vector(B[b][0]), Vector(B[b][1])))
            ws[best] = ws.get(best, 0.0) + moved
            for b, w in ws.items():
                grp = ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)
                if w > 1e-4:
                    grp.add([v.index], w, "REPLACE")
                else:
                    grp.remove([v.index])
            gname = {g.index: g.name for g in ob.vertex_groups}
    print("LIMBS points handed back to the body:", n_arm)


# Arms only move what's on the arm (Melody, Nov 29 2026, Hayden: "Melody's dress seems attached to her arms in her
# animation"). Her full skirt flares out past her body's side edge, right beside her hanging hands, so the rule above
# left it on the arm bones and it lifted with them when she waved and danced. Each arm bone's own thickness is
# measured from the points that are nearly all its own; a point further from the bone than that (plus a little) gives
# its arm weight to the nearest body bone. Hair is left alone (Heather's hair over her arms is kept on them above).
if CFG.get("arm_reach", True):
    gname = {g.index: g.name for g in ob.vertex_groups}
    arm_bones = [b for b in B if b.startswith(("upper_arm.", "forearm.", "hand."))]
    body_bones = [b for b in ("hips", "spine", "chest") if b in B]
    keep_hair = hair_v if SEC else set()
    reach, core = {}, {}
    for b in arm_bones:
        h_, t_ = Vector(B[b][0]), Vector(B[b][1])
        ds = sorted(seg_dist(v.co, h_, t_) for v in me.vertices
                    if any(gname[g.group] == b and g.weight > 0.8 for g in v.groups))
        if ds:
            reach[b] = ds[int(0.97 * (len(ds) - 1))] * 1.3 + 0.02          # puffy sleeves are thick
            core[b] = 0.7 * reach[b]
    n_off = 0
    for v in me.vertices:
        if v.index in keep_hair:
            continue
        ws = {gname[g.group]: g.weight for g in v.groups}
        moved = 0.0
        for b in arm_bones:
            w = ws.get(b, 0.0)
            if w <= 0 or b not in reach:
                continue
            h_, t_ = Vector(B[b][0]), Vector(B[b][1])
            d = seg_dist(v.co, h_, t_)
            k_ = min(1.0, max(0.0, (reach[b] + 0.02 - d) / 0.02))
            # and nothing between the arm and the body (her jacket's hem under her arm): a point nearer the middle
            # than the bone by more than the arm's core is the body's
            s_ = min(1.0, max(0.0, (v.co - h_).dot(t_ - h_) / max(1e-6, (t_ - h_).length_squared)))
            inner = abs((h_ + (t_ - h_) * s_).x) - abs(v.co.x)
            k_ = min(k_, min(1.0, max(0.0, (core[b] + 0.02 - inner) / 0.02)))
            if k_ < 1.0:
                moved += w * (1 - k_)
                ws[b] = w * k_
        if moved > 1e-4:
            n_off += 1
            best = min(body_bones, key=lambda b: seg_dist(v.co, Vector(B[b][0]), Vector(B[b][1])))
            ws[best] = ws.get(best, 0.0) + moved
            for b, w in ws.items():
                grp = ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)
                if w > 1e-4:
                    grp.add([v.index], w, "REPLACE")
                else:
                    grp.remove([v.index])
            gname = {g.index: g.name for g in ob.vertex_groups}
    print("ARMS reach", {b: round(r, 3) for b, r in reach.items()}, "points taken off the arms:", n_off)


# A soft neck: points round the neck (not the arms, hair or bow) go from the chest to the head bone smoothly over a
# band about 20 cm tall, so turning or straightening the head spreads the twist instead of smearing a thin line.
if CFG.get("soft_neck", True):
    nz = B["head"][0][2]
    lo_, hi_ = nz - CFG.get("neck_below", 0.035), nz + CFG.get("neck_above", 0.015)
    keep_ = (hair_v | bow_v) if SEC else set()
    gH, gC = ob.vertex_groups.get("head"), ob.vertex_groups.get("chest")
    if gH and gC:
        names_all = {g.index: g.name for g in ob.vertex_groups}
        n_soft = 0
        # clothes and bags below the chin never follow the head (a backpack's top under her hair tore when she
        # turned her head); above it, white is her teeth and eyes, not her shirt
        body_v = set()
        if PARTS:
            _bp = set(CFG.get("body_parts", ["Backpack", "Shirt", "Overalls", "Shoes"]))
            for p_ in me.polygons:
                if PARTS[part_of_face[p_.index]]["name"] in _bp:
                    body_v.update(p_.vertices)
        for v in me.vertices:
            if v.index in body_v and v.index not in keep_ and v.co.z <= hi_:
                hw = next((g.weight for g in v.groups if names_all[g.group] == "head"), 0.0)
                if hw > 0:
                    gH.remove([v.index])
                    cw = next((g.weight for g in v.groups if names_all[g.group] == "chest"), 0.0)
                    gC.add([v.index], cw + hw, "REPLACE")
                continue
            # the chin hangs forward, so the band takes anything near the middle left to right (not the arms)
            if v.index in keep_:
                continue
            if v.co.z > hi_:
                # above the neck everything is head (the voxel copy fused the chin to the chest, which smeared the
                # mouth when she moved)
                if any(names_all[g.group] != "head" for g in v.groups):
                    for g in list(v.groups):
                        if names_all[g.group] != "head":
                            ob.vertex_groups[names_all[g.group]].remove([v.index])
                    gH.add([v.index], 1.0, "REPLACE")
                    n_soft += 1
                continue
            if v.co.z < lo_:
                # below it nothing follows the head (turning her head used to drag her shoulders and straps)
                hw = next((g.weight for g in v.groups if names_all[g.group] == "head"), 0.0)
                if hw > 0:
                    gH.remove([v.index])
                    cw = next((g.weight for g in v.groups if names_all[g.group] == "chest"), 0.0)
                    gC.add([v.index], cw + hw, "REPLACE")
                continue
            if abs(v.co.x) > CFG.get("neck_halfwidth", 0.09):
                continue
            u = (v.co.z - lo_) / (hi_ - lo_)
            w = u * u * (3 - 2 * u)
            for g in list(v.groups):
                if names_all[g.group] not in ("head", "chest"):
                    ob.vertex_groups[names_all[g.group]].remove([v.index])
            gH.add([v.index], w, "REPLACE")
            gC.add([v.index], 1 - w, "REPLACE")
            n_soft += 1
        print("NECK softened", n_soft, "points")


# The generator sometimes builds the head turned on the body. With the body squared by its feet, turn the head
# bone until the eye line runs left-right too, and keep that as her rest shape (the mesh is re-posed and re-bound).
if 5 < abs(HEAD_TWIST) < 45:
    pb = rig.pose.bones["head"]
    M = pb.bone.matrix_local.to_3x3()
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (M.inverted() @ Matrix.Rotation(math.radians(-HEAD_TWIST), 3, "Z") @ M).to_quaternion()
    bpy.context.view_layer.update()
    arm_mod = next(m for m in ob.modifiers if m.type == "ARMATURE")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=arm_mod.name)
    pb.rotation_quaternion = (1, 0, 0, 0)
    m2 = ob.modifiers.new("Armature", "ARMATURE")
    m2.object = rig
    bpy.context.view_layer.update()
    print("HEAD straightened by", round(-HEAD_TWIST, 1), "degrees")


# Pose test (after the same guide): strike hard poses and measure how far every edge stretches or squashes, per part.
# A ratio of 1.0 is no change; 1.5 means an edge 50% longer than at rest (the texture smears there).
def posetest():
    poses = {
        "rest": lambda p: None,
        "arms_forward": lambda p: (p.rel("upper_arm.L", (X, -1.2)), p.rel("upper_arm.R", (X, -1.2))),
        "arms_out": lambda p: (p.rel("upper_arm.L", (Y, -1.2)), p.rel("upper_arm.R", (Y, 1.2))),
        "elbows_bent": lambda p: (p.rel("forearm.L", (X, -1.4)), p.rel("forearm.R", (X, -1.4))),
        "head_turn": lambda p: p.rel("head", (Z, 0.8)),
        "big_step": lambda p: (p.rel("thigh.L", (X, -0.8)), p.rel("thigh.R", (X, 0.5)), p.rel("shin.R", (X, 0.7))),
        "crouch": lambda p: (p.rel("thigh.L", (X, -1.0)), p.rel("thigh.R", (X, -1.0)), p.rel("shin.L", (X, 1.6)),
                             p.rel("shin.R", (X, 1.6))),
    }
    names = list(poses)

    def fn(t):
        p = Pose(B)
        poses[names[min(len(names) - 1, int(round(t * (len(names) - 1))))]](p)
        return p
    make_action(rig, "posetest", len(names) - 1, fn)
    rig.animation_data.action = bpy.data.actions["posetest"]
    for tr in rig.animation_data.nla_tracks:
        tr.mute = True
    edges = [(e.vertices[0], e.vertices[1]) for e in me.edges]
    epart = {}
    if PARTS:
        for p_ in me.polygons:
            for ek in p_.edge_keys:
                epart.setdefault(ek, part_of_face[p_.index])
    ev = [epart.get(tuple(sorted(e)), 0) for e in edges]
    rest_len = None
    report = {}
    if TE:
        nz_ = B["head"][0][2]
        hz_ = B["hips"][0][2]
        skip_ = (hair_v | bow_v) if SEC else set()
        inb = np.array([(v.index not in skip_) and abs(v.co.x) < edges_["L" if v.co.x > 0 else "R"][0] - 0.02 and hz_ + 0.05 < v.co.z < nz_ - 0.05
                        for v in me.vertices])
        tmask = np.array([inb[a] and inb[b] for a, b in edges])
    dg = bpy.context.evaluated_depsgraph_get()
    for i, nm in enumerate(names):
        bpy.context.scene.frame_set(i)
        dg.update()
        em = ob.evaluated_get(dg).to_mesh()
        co = np.empty(len(em.vertices) * 3)
        em.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        ob.evaluated_get(dg).to_mesh_clear()
        L = np.array([np.linalg.norm(co[a] - co[b]) for a, b in edges]) + 1e-6
        if rest_len is None:
            rest_len = L
            continue
        r = np.maximum(L / rest_len, rest_len / L)
        per = {}
        for k in range(len(PARTS) if PARTS else 1):
            m = np.array(ev) == k
            if m.any():
                per[PARTS[k]["name"] if PARTS else "all"] = [round(float(np.percentile(r[m], 95)), 2), round(float(r[m].max()), 2)]
        if TE:
            # the body itself (inside the side edges, hips to just under the chin): should hardly move in an arm,
            # head or leg pose; this is the stretch Hayden saw
            per["Torso"] = [round(float(np.percentile(r[tmask], 95)), 2), round(float(r[tmask].max()), 2)]
        report[nm] = per
        worst = max(per.items(), key=lambda kv: kv[1][0])
        print("POSE", nm, "worst part (95th pct, max):", worst[0], worst[1])
    json.dump(report, open(OUT + "/posetest.json", "w"), indent=1)
    bpy.ops.wm.save_as_mainfile(filepath=OUT + "/posetest.blend", copy=True)     # for render_poses.py
    act = bpy.data.actions["posetest"]
    for tr in list(rig.animation_data.nla_tracks):
        if tr.name == "posetest":
            rig.animation_data.nla_tracks.remove(tr)
    rig.animation_data.action = None
    bpy.data.actions.remove(act)
    bpy.context.scene.frame_set(0)


posetest()


def idle(t):
    # A kid standing about (4 s): breathing, shifting her weight from foot to foot, looking off one way then the
    # other with a little head tilt, her arms drifting
    ph = 2 * math.pi * t
    s, s2 = math.sin(ph), math.sin(2 * ph)
    look = math.sin(ph) ** 3                          # holds at each side, quick in between
    p = Pose(B)
    p.rel("hips", (Y, 0.04 * s))
    p.rel("spine", (Y, -0.03 * s), (X, 0.02 * s2))
    p.rel("chest", (X, 0.025 * s2))
    p.rel("head", (Z, 0.25 * look), (Y, -0.08 * look + 0.03 * s2), (X, -0.04 * abs(look)))
    p.rel("upper_arm.L", (Y, -0.08 - 0.04 * s2), (X, 0.05 * s))
    p.rel("upper_arm.R", (Y, 0.08 + 0.04 * s2), (X, -0.05 * s))
    p.rel("forearm.L", (X, -0.12))
    p.rel("forearm.R", (X, -0.12))
    p.offset = Vector((0.012 * s, 0, 0.008 * s2))
    return p


def walk(t):
    # A bouncy little kid walk: quick steps, a big bob up on each step, a waddle from side to side, arms swinging
    # well forward and back with the elbows bent, the head bobbing a beat behind, the chest twisting into each stride
    p = K.biped_walk(B, t, stride=0.62, arm=0.75, bob=0.055)
    s_ = math.sin(2 * math.pi * t)
    c_ = math.cos(2 * math.pi * t)
    p.rel("hips", (Y, 0.07 * s_), (Z, 0.06 * s_))
    p.rel("chest", (Y, -0.05 * s_), (Z, -0.09 * s_))
    p.rel("head", (X, -0.04 + 0.07 * abs(c_)), (Y, 0.08 * s_), (Z, 0.05 * s_))
    p.rel("forearm.L", (X, -0.35 - 0.15 * max(0.0, s_)))
    p.rel("forearm.R", (X, -0.35 - 0.15 * max(0.0, -s_)))
    return p


bpy.context.scene.render.fps = 30
make_action(rig, "idle", 120, idle)
make_action(rig, "walk", 30, walk)


def run(t):
    # A kid's run: the friends' run with a bigger bounce, the head bobbing and the chest twisting into each stride
    p = K.biped_run(B, t)
    s_ = math.sin(2 * math.pi * t)
    p.rel("hips", (Y, 0.07 * s_))
    p.rel("head", (Y, 0.05 * s_))
    p.offset = Vector((0, 0, 0.06 * abs(s_)))
    return p


def jump(t):
    # Crouch, spring up with her arms thrown up, tuck in the air, land and squash back to standing (one second)
    def ease(x):
        return x * x * (3 - 2 * x)
    p = Pose(B)
    if t < 0.22:                                       # crouch
        k, air, arms = ease(t / 0.22), 0.0, 0.0
    elif t < 0.34:                                     # push off
        k, air, arms = 1 - ease((t - 0.22) / 0.12), 0.0, ease((t - 0.22) / 0.12)
    elif t < 0.78:                                     # in the air
        u = (t - 0.34) / 0.44
        k, air, arms = 0.0, 4 * u * (1 - u), 1 - 0.6 * u
    elif t < 0.9:                                      # land
        k, air, arms = ease((t - 0.78) / 0.12) * 0.8, 0.0, 0.4 * (1 - (t - 0.78) / 0.12)
    else:                                              # stand back up
        k, air, arms = 0.8 * (1 - ease((t - 0.9) / 0.1)), 0.0, 0.0
    tuck = air
    for side, sg in (("L", -1), ("R", 1)):                 # world axes: the left arm (+x) lifts out with a -Y turn
        p.rel(f"thigh.{side}", (X, -0.7 * k - 0.6 * tuck))
        p.rel(f"shin.{side}", (X, 1.2 * k + 0.9 * tuck))
        p.rel(f"foot.{side}", (X, -0.4 * k))
        p.rel(f"upper_arm.{side}", (Y, sg * (0.2 + 1.9 * arms)), (X, -0.5 * arms))
        p.rel(f"forearm.{side}", (X, -0.4 * arms))
    p.rel("spine", (X, 0.25 * k - 0.1 * air))
    p.rel("head", (X, -0.15 * k + 0.1 * air))
    p.offset = Vector((0, 0, -0.12 * k + 0.38 * air))
    return p


make_action(rig, "run", 20, run)
make_action(rig, "jump", 30, jump)


def wave(t):
    # Hello! Her right arm goes up and waves from the elbow three times, she leans into it and bounces on her toes
    up = min(1.0, t / 0.15) if t < 0.85 else max(0.0, (1 - t) / 0.15)
    up = up * up * (3 - 2 * up)
    w = math.sin(2 * math.pi * 3 * t) * up
    p = Pose(B)
    # a chibi's arm is short and her head is big: lifted straight up it sweeps across her cheek, so the upper arm
    # goes a little above level, out to the side, and the forearm points up from the elbow to wave
    p.rel("upper_arm.R", (Y, 1.85 * up), (X, -0.25 * up))
    p.rel("forearm.R", (Y, 1.15 * up + 0.4 * w))
    p.rel("upper_arm.L", (Y, -0.15))
    p.rel("spine", (Y, -0.06 * up))
    p.rel("head", (Y, -0.12 * up), (Z, 0.08 * up))
    p.offset = Vector((0, 0, 0.012 * abs(math.sin(2 * math.pi * 3 * t)) * up))
    return p


make_action(rig, "wave", 60, wave)


def bake_swing(name, frames, fn):
    """Spring swing for the hair and bow over an action: they lag behind the head's turns and flick with the body's
    bounce, run round the loop three times so the last lap starts where it ends."""
    if not SEC:
        return
    act = bpy.data.actions[name]
    rig.animation_data.action = act
    heads, bounce = [], []
    for f in range(frames + 1):
        p = fn(f / frames)
        e = p.abs("head").to_euler()
        heads.append((e.x, e.y))
        bounce.append(p.offset.z)
    for bone, stiff, damp, flick in (("hair", 90.0, 9.0, 18.0), ("bow", 160.0, 7.0, 10.0)):
        if bone not in B:
            continue
        dt = 1 / 30
        ang = [0.0, 0.0]
        vel = [0.0, 0.0]
        out = []
        for lap in range(3):
            for f in range(frames + 1):
                fp, fn_ = max(0, f - 1), min(frames, f + 1)
                acc_z = (bounce[fn_] - 2 * bounce[f] + bounce[fp]) / (dt * dt)
                for k in (0, 1):
                    # the spring pulls toward hanging straight in the world: minus the head's own tilt
                    target = -heads[f][k] * 0.8
                    force = stiff * (target - ang[k]) - damp * vel[k] + (flick * acc_z * dt if k == 0 else 0)
                    vel[k] += force * dt
                    ang[k] += vel[k] * dt
                if lap == 2:
                    out.append((ang[0], ang[1]))
        pb = rig.pose.bones[bone]
        M = pb.bone.matrix_local.to_3x3()
        for f, (ax, ay) in enumerate(out):
            R = Matrix.Rotation(ax, 3, "X") @ Matrix.Rotation(ay, 3, "Y")
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = (M.inverted() @ R @ M).to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=f)


for nm_, fr_, fn_ in (("idle", 120, idle), ("walk", 30, walk), ("run", 20, run), ("jump", 30, jump), ("wave", 60, wave)):
    bake_swing(nm_, fr_, fn_)
rest_pose(rig)
bpy.ops.wm.save_as_mainfile(filepath=OUT + "/rigged.blend")
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
rig.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT + "/rigged.glb", export_format="GLB", use_selection=True, export_animations=True, export_cameras=False,
                          export_lights=False)
print("RIG done", len(me.vertices), "verts", len(me.polygons), "faces")
