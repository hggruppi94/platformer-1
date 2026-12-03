# hero_base's face as separate layers (Dec 3 2026): eyes, brows, lashes, mouths, teeth, tongue and marks, each a small
# mesh drawn flat in front of the face and projected onto it (a hair off the skin), skinned 100% to the head bone, each
# with its own named material, so the game can show, hide and recolour them by name.
#   blender -b hero_base_anim.blend --python hb_face.py -- <out.blend>
# Every part has the same slider keys (eye_size, eye_lids, eye_spacing, smile, brow_raise; a key that doesn't touch a
# part is there with no movement, so the game can drive them all together by name) and the body's keys (girl, build,
# cheeks, jaw, nose, chin), copied from the skin right under each point, so the face moves with the head under it.
import bpy, bmesh, sys, math, random
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

OUT = sys.argv[sys.argv.index("--") + 1]
body = bpy.data.objects["hero_base"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
me = body.data
basis = np.array([v.co[:] for v in me.vertices])
BODY_KEYS = [k.name for k in me.shape_keys.key_blocks[1:]]
kco = {k: np.array([v.co[:] for v in me.shape_keys.key_blocks[k].data]) for k in BODY_KEYS}
bvh = BVHTree.FromPolygons([tuple(v) for v in basis], [tuple(p.vertices) for p in me.polygons])
headg = body.vertex_groups["head"].index
headw = np.zeros(len(basis))
for v in me.vertices:
    for g in v.groups:
        if g.group == headg:
            headw[v.index] = g.weight
SLIDERS = ["eye_size", "eye_lids", "eye_spacing", "smile", "brow_raise", "brow_thick", "lopsided"]
LIMITS = {"eye_size": (-1, 1), "eye_lids": (0, 1), "eye_spacing": (-1, 1), "smile": (-1, 1), "brow_raise": (-1, 1),
          "brow_thick": (0, 1), "lopsided": (-1, 1)}
ZERO = {k: 0.0 for k in SLIDERS}
worst_head = [1.0]


# ---------------------------------------------------------------- shapes, drawn flat: x across, z up, in metres
def radial(cx, cz, rfun, rings=7, segs=36):
    """a filled shape round a middle: rfun(angle) -> (dx, dz) at its edge; rings of points scaled in"""
    pts, faces = [(cx, cz)], []
    for k in range(1, rings + 1):
        for j in range(segs):
            dx, dz = rfun(2 * math.pi * j / segs)
            pts.append((cx + dx * k / rings, cz + dz * k / rings))
    for j in range(segs):
        faces.append((0, 1 + j, 1 + (j + 1) % segs))
    for k in range(1, rings):
        a, b = 1 + (k - 1) * segs, 1 + k * segs
        for j in range(segs):
            j2 = (j + 1) % segs
            faces.append((a + j, b + j, b + j2, a + j2))
    return pts, faces


def ellipse(cx, cz, rx, rz, **kw):
    return radial(cx, cz, lambda t: (rx * math.cos(t), rz * math.sin(t)), **kw)


def star(cx, cz, r, **kw):
    # a four-pointed sparkle
    return radial(cx, cz, lambda t: ((0.3 + 0.7 * abs(math.cos(2 * t)) ** 6) * r * math.cos(t),
                                     (0.3 + 0.7 * abs(math.cos(2 * t)) ** 6) * r * math.sin(t)), rings=3, segs=48)


def strip(A, B, n=24, m=2):
    """the band between two curves A(t) and B(t), t in 0..1"""
    pts, faces = [], []
    for i in range(n + 1):
        a, b = A(i / n), B(i / n)
        for j in range(m + 1):
            s = j / m
            pts.append((a[0] + (b[0] - a[0]) * s, a[1] + (b[1] - a[1]) * s))
    for i in range(n):
        for j in range(m):
            q = i * (m + 1) + j
            faces.append((q, q + 1, q + m + 2, q + m + 1))
    return pts, faces


def join(*parts):
    pts, faces = [], []
    for p, f in parts:
        o = len(pts)
        pts += p
        faces += [tuple(i + o for i in fc) for fc in f]
    return pts, faces


# ---------------------------------------------------------------- the face's parts, as functions of the sliders
EYE_Z, EYE_X = 0.905, 0.060


def eye_frame(sgn, p):
    S = 1 + 0.25 * p["eye_size"]
    return sgn * (EYE_X + 0.012 * p["eye_spacing"]), EYE_Z, S


def lids(pts, cz, S, p):
    # half-lidded: everything above the lid line is pressed down towards it
    zl = cz + 0.003 * S
    k = 0.8 * p["eye_lids"]
    return [(x, z - k * (z - zl)) if z > zl else (x, z) for x, z in pts]


def eye_layer(kind, style):
    def fn(p):
        out = []
        for sgn in (1, -1):
            cx, cz, S = eye_frame(sgn, p)
            if kind == "white":
                pts, f = ellipse(cx, cz, 0.027 * S, 0.031 * S)
            elif kind == "iris":
                pts, f = ellipse(cx, cz - 0.002 * S, 0.0200 * S, 0.0225 * S)
            elif kind == "pupil":
                pts, f = ellipse(cx, cz - 0.002 * S, 0.0102 * S, 0.0118 * S)
            else:                                   # the shine: two sparkles (stars) or two round glints
                big = (cx - 0.007 * S, cz + 0.008 * S)
                small = (cx + 0.006 * S, cz - 0.008 * S)
                if style == "Star":
                    pts, f = join(star(big[0], big[1], 0.0135 * S), star(small[0], small[1], 0.0065 * S))
                else:
                    pts, f = join(ellipse(big[0], big[1], 0.0058 * S, 0.0062 * S, rings=2, segs=20),
                                  ellipse(small[0], small[1], 0.0026 * S, 0.0028 * S, rings=1, segs=12))
            out.append((lids(pts, cz, S, p), f))
        return join(*out)
    return fn


def lashes(p, long=False):
    out = []
    for sgn in (1, -1):
        cx, cz, S = eye_frame(sgn, p)
        rx, rz = 0.027 * S, 0.031 * S
        def arc(t, grow):
            th = math.radians(20 + 140 * t)
            r = 1.0 + grow * ((0.16 + 0.3 * (t if sgn < 0 else 1 - t) ** 2) if long else
                              (0.09 + 0.12 * (t if sgn < 0 else 1 - t) ** 3))      # thicker at the outer corner
            return (cx + rx * r * math.cos(th), cz + rz * r * math.sin(th))
        pts, f = strip(lambda t: arc(t, 0.0), lambda t: arc(t, 1.0), n=28, m=1)
        out.append((lids(pts, cz, S, p), f))
    return join(*out)


def brows(p):
    out = []
    for sgn in (1, -1):
        cx, cz, S = eye_frame(sgn, p)
        z0 = 0.949 + 0.012 * p["brow_raise"] + 0.006 * (S - 1)
        w = 0.019
        def edge(t, up):
            x = cx + sgn * (-w + 2 * w * t)                       # inner end first
            z = z0 + 0.005 * math.sin(math.pi * t) - 0.002 * (1 - t)
            thick = (0.0028 + 0.0022 * math.sin(math.pi * min(1, t * 1.3))) * (1 + 1.3 * p["brow_thick"])
            return (x, z + (thick if up else 0))
        out.append(strip(lambda t: edge(t, False), lambda t: edge(t, True), n=20, m=1))
    return join(*out)


MZ = 0.846


def smile_line(p):
    s = p["smile"]
    w, d = 0.019 * (1 + 0.3 * s), 0.0065 * (1 + 0.8 * s)
    def c(t, up):
        x = -w + 2 * w * t
        th = 0.0015 + 0.0021 * math.sin(math.pi * t)
        return (x, MZ - d * math.sin(math.pi * t) + (th if up else -th) + 0.005 * p["lopsided"] * x / w)
    return strip(lambda t: c(t, False), lambda t: c(t, True), n=28, m=1)


def grin_curves(p):
    s = p["smile"]
    w = 0.027 * (1 + 0.25 * s)
    lop = lambda t: 0.006 * p["lopsided"] * (2 * t - 1)          # one corner up, the other down
    top = lambda t: (-w + 2 * w * t, MZ + 0.004 - 0.003 * math.sin(math.pi * t) + lop(t))
    bot = lambda t: (-w + 2 * w * t, MZ + 0.004 - (0.006 + 0.018 * (1 + 0.5 * s)) * math.sin(math.pi * t) ** 0.8 + lop(t))
    return top, bot


def grin(p):
    top, bot = grin_curves(p)
    return strip(top, bot, n=28, m=4)


def teeth(kind):
    def fn(p):
        top, bot = grin_curves(p)
        def piece(t0, t1):
            T = lambda u: top(t0 + (t1 - t0) * u)
            Bt = lambda u: (T(u)[0], max(T(u)[1] - 0.0045, bot(t0 + (t1 - t0) * u)[1] + 0.0015))
            return strip(lambda u: (T(u)[0], T(u)[1] - 0.0004), Bt, n=10, m=1)
        if kind == "Teeth":
            return piece(0.13, 0.87)
        if kind == "Teeth Gap":
            return join(piece(0.13, 0.475), piece(0.525, 0.87))
        return join(piece(0.13, 0.36), piece(0.5, 0.87))          # one tooth beside the middle missing
    return fn


def tongue(p):
    top, bot = grin_curves(p)
    B = lambda u: bot(0.3 + 0.4 * u)
    return strip(lambda u: (B(u)[0], B(u)[1] + 0.0004), lambda u: (B(u)[0], B(u)[1] + 0.0065 * math.sin(math.pi * u) + 0.0004), n=12, m=2)


CHEEK = (0.086, 0.864)


def blush(p):
    return join(*[ellipse(sgn * CHEEK[0], CHEEK[1], 0.024, 0.016, rings=3, segs=24) for sgn in (1, -1)])


def freckles(p):
    rnd = random.Random(7)
    parts = []
    for i in range(22):
        sgn = 1 if i % 2 else -1
        x = sgn * rnd.uniform(0.024, 0.08)
        z = rnd.uniform(0.861, 0.874) + 0.004 * (1 - abs(x) / 0.08)
        r = rnd.uniform(0.0014, 0.0022)
        parts.append(ellipse(x, z, r, r, rings=1, segs=10))
    return join(*parts)


def crescent(p):
    cx, cz = EYE_X, 0.865
    def arc(t, inner):
        th = math.radians(205 + 130 * t)
        r = 0.0163 - (0.0069 * math.sin(math.pi * t) if inner else 0)
        return (cx + r * math.cos(th), cz + 0.008 + r * math.sin(th))
    return strip(lambda t: arc(t, False), lambda t: arc(t, True), n=20, m=1)


def plaster(p):
    cx, cz, a = -0.082, 0.86, math.radians(-22)
    def P(u, v):
        x, z = (u - 0.5) * 0.03, (v - 0.5) * 0.014
        return (cx + x * math.cos(a) - z * math.sin(a), cz + x * math.sin(a) + z * math.cos(a))
    return strip(lambda t: P(t, 0), lambda t: P(t, 1), n=8, m=3)


def plaster_knee(p):
    # on the left knee, a little below the kneecap's middle (the knee is where thigh.L meets shin.L)
    kx, kz = KNEE[0] + 0.004, KNEE[1] - 0.006
    def P(u, v):
        return (kx + (u - 0.5) * 0.034, kz + (v - 0.5) * 0.016)
    return strip(lambda t: P(t, 0), lambda t: P(t, 1), n=10, m=4)


KNEE = (rig.data.bones["shin.L"].head_local.x, rig.data.bones["shin.L"].head_local.z)


# ---------------------------------------------------------------- materials
def mat(name, rgb, emit=0.0, alpha_img=None, rough=0.5):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = (*rgb, 1)
    bs.inputs["Roughness"].default_value = rough
    # flat cartoon parts: little shine of their own (a glossy eye reflects the sky as a grey film when the cheek
    # under it bulges and tilts it); the eye's own shine is the "Eye Shine" part
    for nm in ("Specular IOR Level", "Specular"):
        if nm in bs.inputs:
            bs.inputs[nm].default_value = 0.15
            break
    if emit:
        bs.inputs["Emission Color"].default_value = (*rgb, 1)
        bs.inputs["Emission Strength"].default_value = emit
    if alpha_img is not None:
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = alpha_img
        nt.links.new(tx.outputs["Alpha"], bs.inputs["Alpha"])
        try:
            m.surface_render_method = "BLENDED"
        except Exception:
            m.blend_method = "BLEND"
    return m


# a soft round fall-off for the blush: full in the middle, nothing at the edge
N = 64
img = bpy.data.images.new("blush_falloff", N, N, alpha=True)
px = np.zeros((N, N, 4), np.float32)
yy, xx = np.mgrid[0:N, 0:N]
r = np.hypot((xx + 0.5) / N - 0.5, (yy + 0.5) / N - 0.5) * 2
px[..., :3] = 1
px[..., 3] = np.clip(1 - r, 0, 1) ** 0.8 * 0.95
img.pixels.foreach_set(px.ravel())
img.pack()

M = {
    "Eye White": mat("Eye White", (0.97, 0.96, 0.95), rough=0.7),
    "Iris": mat("Iris", (0.22, 0.11, 0.04), rough=0.7),
    "Iris Shimmer": mat("Iris Shimmer", (0.52, 0.36, 0.85), emit=0.25, rough=0.45),
    "Pupil": mat("Pupil", (0.02, 0.02, 0.03), rough=0.7),
    "Eye Shine": mat("Eye Shine", (1, 1, 1), emit=0.4, rough=0.2),
    "Lashes": mat("Lashes", (0.04, 0.03, 0.03)),
    "Brow": mat("Brow", (0.2, 0.12, 0.07)),
    "Mouth": mat("Mouth", (0.2, 0.035, 0.045)),
    "Teeth": mat("Teeth", (0.98, 0.97, 0.94), rough=0.6),
    "Tongue": mat("Tongue", (0.9, 0.42, 0.45)),
    "Freckles": mat("Freckles", (0.5, 0.27, 0.16)),
    "Crescent Mark": mat("Crescent Mark", (0.2, 0.95, 0.85), emit=2.0),
    "Plaster": mat("Plaster", (0.93, 0.8, 0.64)),
    "Blush": mat("Blush", (0.93, 0.33, 0.42), alpha_img=img),
    "Glow Blush": mat("Glow Blush", (1.0, 0.4, 0.6), emit=2.0, alpha_img=img),
}


# ---------------------------------------------------------------- onto the head
def project(pts2d, off, track_head=True):
    """each flat point onto the face along +y (front is -y), lifted `off` along the skin's normal; returns points, the
    face it landed on and the weights of that face's corners (for copying the body's keys)"""
    P, hit = [], []
    for x, z in pts2d:
        loc, nrm, fi, _ = bvh.ray_cast(Vector((x, -0.6, z)), Vector((0, 1, 0)))
        if loc is None:
            loc, nrm, fi, _ = bvh.find_nearest(Vector((x, -0.2, z)))
        poly = me.polygons[fi]
        vs = list(poly.vertices)
        w = poly_3d_calc([Vector(basis[i]) for i in vs], loc)
        if track_head:
            worst_head[0] = min(worst_head[0], float(sum(headw[i] * wi for i, wi in zip(vs, w))))
        P.append(np.array(loc + nrm.normalized() * off))
        hit.append((vs, np.array(w)))
    return np.array(P), hit


def build(name, layers, skin="head"):
    """layers: (material name, shape function of the sliders, layer number); one object, every slider key and body key.
    skin "head": all on the head bone; "sample": the bone weights of the skin under each point (for a knee)"""
    track = skin == "head"
    allp, faces, mats, uvs, layer_of = [], [], [], [], []
    for li, (mn, fn, lay) in enumerate(layers):
        p2, f = fn(ZERO)
        o = len(allp)
        xs, zs = [q[0] for q in p2], [q[1] for q in p2]
        x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
        allp += p2
        faces += [tuple(i + o for i in fc) for fc in f]
        mats += [li] * len(f)
        uvs += [((q[0] - x0) / max(1e-6, x1 - x0), (q[1] - z0) / max(1e-6, z1 - z0)) for q in p2]
        layer_of += [lay] * len(p2)
    offs = [0.0015 + 0.0007 * l for l in layer_of]   # high enough that a bulging cheek stays under the eye

    def place(p):
        flat = []
        for mn, fn, lay in layers:
            flat += fn(p)[0]
        out, hit = [], []
        for q, off in zip(flat, offs):
            P, h = project([q], off, track)
            out.append(P[0]); hit.append(h[0])
        return np.array(out), hit

    base, hit = place(ZERO)
    m = bpy.data.meshes.new(name)
    m.from_pydata([tuple(v) for v in base], [], faces)
    m.update()
    ob = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(ob)
    for mn, fn, lay in layers:
        ob.data.materials.append(M[mn])
    for i, poly in enumerate(m.polygons):
        poly.material_index = mats[i]
        poly.use_smooth = True
    uvl = m.uv_layers.new(name="UV")
    for poly in m.polygons:
        for li in poly.loop_indices:
            uvl.data[li].uv = uvs[m.loops[li].vertex_index]
    if skin == "head":
        g = ob.vertex_groups.new(name="head")
        g.add(list(range(len(base))), 1.0, "REPLACE")
    else:
        groups = {}
        for vi, (vs, ws) in enumerate(hit):
            acc = {}
            for i, w in zip(vs, ws):
                for gr in me.vertices[i].groups:
                    nm = body.vertex_groups[gr.group].name
                    acc[nm] = acc.get(nm, 0.0) + w * gr.weight
            tot = sum(acc.values()) or 1.0
            for nm, w in acc.items():
                if w / tot > 1e-3:
                    if nm not in groups:
                        groups[nm] = ob.vertex_groups.new(name=nm)
                    groups[nm].add([vi], w / tot, "REPLACE")
        print("FACE part", name, "follows", sorted(groups))
    ob.parent = rig
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    ob.shape_key_add(name="Basis", from_mix=False)
    for k in SLIDERS:
        p = dict(ZERO)
        p[k] = 1.0
        co, _ = place(p)
        kb = ob.shape_key_add(name=k, from_mix=False)
        kb.slider_min, kb.slider_max = LIMITS[k][0], 1.0
        kb.data.foreach_set("co", co.ravel())
    for k in BODY_KEYS:                       # the skin's own movement right under each point
        d = np.array([sum(w * (kco[k][i] - basis[i]) for i, w in zip(vs, ws)) for vs, ws in hit])
        kb = ob.shape_key_add(name=k, from_mix=False)
        kb.slider_min = me.shape_keys.key_blocks[k].slider_min
        kb.data.foreach_set("co", (base + d).ravel())
    print("FACE part", name, len(base), "points", len(m.polygons), "faces")
    return ob


eyes = lambda style: [("Eye White", eye_layer("white", style), 0),
                      ("Iris Shimmer" if style == "Shimmer" else "Iris", eye_layer("iris", style), 1),
                      ("Pupil", eye_layer("pupil", style), 2), ("Eye Shine", eye_layer("shine", style), 3)]
for st in ("Plain", "Star", "Shimmer"):
    build("Eyes " + st, eyes(st))
build("Lashes", [("Lashes", lashes, 4)])
build("Lashes Long", [("Lashes", lambda p: lashes(p, True), 4)])
build("Brows", [("Brow", brows, 0)])
build("Mouth Smile", [("Mouth", smile_line, 0)])
build("Mouth Grin", [("Mouth", grin, 0)])
for t in ("Teeth", "Teeth Gap", "Teeth Missing"):
    build(t, [("Teeth", teeth(t), 1)])
build("Tongue", [("Tongue", tongue, 1)])
build("Freckles", [("Freckles", freckles, 0)])
build("Crescent Mark", [("Crescent Mark", crescent, 0)])
build("Plaster", [("Plaster", plaster, 0)])
build("Plaster Knee", [("Plaster", plaster_knee, 0)], skin="sample")
build("Blush", [("Blush", blush, 0)])
build("Glow Blush", [("Glow Blush", blush, 1)])
print("FACE head weight under the parts, lowest", round(worst_head[0], 3))
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("FACE done", OUT)
