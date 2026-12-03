# hero_base's shoes and hat-squashed hair (Dec 3 2026), from the in-game check before merging the hero rework:
# the body was barefoot, so the wardrobe's recoloured shoes (rainbow sneakers, sparkle slippers) showed nothing, and a
# beanie rode high on a quiff. Run on source_art/characters/hero_base.blend, which it saves:
#   blender -b source_art/characters/hero_base.blend --python tools/hero_base_shoes_hat.py
#
#   1. "Shoes": a rounded storybook sneaker shell round each foot, from the body's own foot (everything below the ankle),
#      closed and smoothed into one soft shape, then pushed out to at least SHELL off the skin so nothing pokes
#      through. Skinned fully to foot.L or foot.R, the body's shape keys copied from the skin under it, material
#      "Shoes" (warm brown; Hero.apply and the wardrobe recolour it by name). The body's own foot faces under it get
#      their own material, "Feet" (a copy of Skin), so the game can hide them while shoes are on.
#   2. A "hat" shape key on every "Hair <Style>" mesh: hair above the brim line squashed down to a thin layer on the
#      scalp, which the game turns on under a hat that covers the head (Cosmetics.COVERS).
import bpy, bmesh, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

ANKLE = 0.075            # the shoe's top edge (metres up from the floor; the ankle bone sits about here)
SHELL = 0.005            # the least the shoe stands off the skin
BRIM = 0.97              # hair above this height goes under a covering hat
FLAT = 0.012             # how thick the hair stays under the hat

body = bpy.data.objects["hero_base"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
me = body.data
keys = [k.name for k in me.shape_keys.key_blocks[1:]]
basis = np.array([v.co[:] for v in me.vertices])
kco = {k: np.array([v.co[:] for v in me.shape_keys.key_blocks[k].data]) for k in keys}
bvh = BVHTree.FromPolygons([tuple(v) for v in basis], [tuple(p.vertices) for p in me.polygons])


def signed(p):
    loc, nrm, fi, dist = bvh.find_nearest(Vector(p))
    return math.copysign(dist, (Vector(p) - loc).dot(nrm)), np.array(nrm[:]), fi, loc


def copy_keys(ob, P):
    """the body's shape keys on a new mesh: each point moves as the skin under it does"""
    ob.shape_key_add(name="Basis", from_mix=False)
    for k in keys:
        dk = []
        for p in P:
            _d, _n, fi, loc = signed(p)
            vs = list(me.polygons[fi].vertices)
            w = poly_3d_calc([Vector(basis[j]) for j in vs], loc)
            dk.append(sum(wi * (kco[k][j] - basis[j]) for j, wi in zip(vs, w)))
        kb = ob.shape_key_add(name=k, from_mix=False)
        kb.slider_min = me.shape_keys.key_blocks[k].slider_min
        kb.data.foreach_set("co", (P + np.array(dk)).ravel())
        kb.value = 0.0


# ---------------------------------------------------------------- 1. shoes
for o in [o for o in bpy.data.objects if o.name.startswith("Shoes")]:
    bpy.data.objects.remove(o)
foot = basis[:, 2] < ANKLE
# the bare feet: their own material ("Feet", a copy of Skin) so they can be hidden under the shoes
skin_mat = next(m for m in me.materials if m.name == "Skin")
feet_mat = bpy.data.materials.get("Feet") or skin_mat.copy()
feet_mat.name = "Feet"
if "Feet" not in [m.name for m in me.materials]:
    me.materials.append(feet_mat)
fi_feet = [m.name for m in me.materials].index("Feet")
nfeet = 0
for poly in me.polygons:
    if all(foot[j] for j in poly.vertices):
        poly.material_index = fi_feet
        nfeet += 1
shoes_mat = bpy.data.materials.get("Shoes") or bpy.data.materials.new("Shoes")
shoes_mat.use_nodes = True
bs = next(n for n in shoes_mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
bs.inputs["Base Color"].default_value = (0.36, 0.2, 0.11, 1)          # warm brown (linear)
bs.inputs["Roughness"].default_value = 0.6
made = []
for side, bone in ((1, "foot.L"), (-1, "foot.R")):
    sel = foot & (np.sign(basis[:, 0]) == side)
    bm = bmesh.new()
    vm = {}
    for poly in me.polygons:
        if poly.material_index == fi_feet and all(sel[j] for j in poly.vertices):
            vs = []
            for j in poly.vertices:
                if j not in vm:
                    vm[j] = bm.verts.new(Vector(basis[j]))
                vs.append(vm[j])
            try:
                bm.faces.new(vs)
            except ValueError:
                pass
    sm = bpy.data.meshes.new("Shoe " + bone)
    bm.to_mesh(sm); bm.free()
    ob = bpy.data.objects.new("Shoe " + bone, sm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    # A rounded shell over the foot (a storybook sneaker, not a sock with toes): the foot's own surface, smoothed
    # over and over, and after every round pushed back out to at least SHELL off the skin. The smoothing fills the
    # gaps between the toes; the push keeps every toe inside. (A closed voxel shell, smoothed and pushed out only at
    # the end, came out too coarse: the toes poked through between its points.)
    sm = ob.data
    bmc = bmesh.new(); bmc.from_mesh(sm)
    for rnd in range(30):
        bmesh.ops.smooth_vert(bmc, verts=bmc.verts, factor=0.6, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in bmc.verts:
            d, n, _fi, loc = signed(v.co)
            if d < SHELL * 1.6:
                v.co = Vector(loc) + Vector(n) * SHELL * 1.6
    bmc.to_mesh(sm); bmc.free()
    dm = ob.modifiers.new("Less", "DECIMATE"); dm.ratio = min(1.0, 1100 / max(1, len(sm.polygons)))
    bpy.ops.object.modifier_apply(modifier=dm.name)
    sm = ob.data
    # out to SHELL off the skin everywhere once more (the cut-down shell's flat faces cut corners), the sole flat on
    # the floor, and the top edge at the ankle
    P = np.array([v.co[:] for v in sm.vertices])
    for i, p in enumerate(P):
        d, n, _fi, loc = signed(p)
        if d < SHELL * 1.6:
            P[i] = np.array(loc[:]) + n * SHELL * 1.6
    P[:, 2] = np.clip(P[:, 2], 0.0, ANKLE + 0.008)
    for i, v in enumerate(sm.vertices):
        v.co = P[i]
    for poly in sm.polygons:
        poly.use_smooth = True
    made.append((ob, bone, P))
# one object "Shoes", both feet
bpy.ops.object.select_all(action="DESELECT")
for ob, _b, _P in made:
    ob.select_set(True)
bpy.context.view_layer.objects.active = made[0][0]
bpy.ops.object.join()
shoes = bpy.context.view_layer.objects.active
shoes.name = "Shoes"
shoes.data.name = "Shoes"
shoes.data.materials.clear()
shoes.data.materials.append(shoes_mat)
P = np.array([v.co[:] for v in shoes.data.vertices])
shoes.vertex_groups.clear()
gl = shoes.vertex_groups.new(name="foot.L")
gr = shoes.vertex_groups.new(name="foot.R")
for i, p in enumerate(P):
    (gl if p[0] > 0 else gr).add([i], 1.0, "REPLACE")
shoes.parent = rig
am = shoes.modifiers.new("Armature", "ARMATURE"); am.object = rig
copy_keys(shoes, P)
print("SHOES", len(shoes.data.polygons), "faces;", nfeet, "foot faces on the body now 'Feet'")

# ---------------------------------------------------------------- 2. the "hat" key on every hairstyle
for ob in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Hair ")]:
    hm = ob.data
    if hm.shape_keys and "hat" in hm.shape_keys.key_blocks:
        ob.shape_key_remove(hm.shape_keys.key_blocks["hat"])
    if not hm.shape_keys:
        ob.shape_key_add(name="Basis", from_mix=False)
    B = np.array([v.co[:] for v in hm.shape_keys.key_blocks[0].data])
    Q = B.copy()
    moved = 0
    for i, p in enumerate(B):
        if p[2] < BRIM:
            continue
        d, n, _fi, loc = signed(p)
        if d > FLAT:
            # squashed down to the scalp, fading in over 2 cm above the brim so long hair isn't torn at it
            k = min(1.0, (p[2] - BRIM) / 0.02)
            want = FLAT + (d - FLAT) * 0.12
            Q[i] = p - n * (d - want) * k
            moved += 1
    kb = ob.shape_key_add(name="hat", from_mix=False)
    kb.data.foreach_set("co", Q.ravel())
    kb.value = 0.0
    print("HAT", ob.name, moved, "points squashed")
for o in bpy.data.objects:
    if o.type == "MESH" and o.data.shape_keys:
        for k in o.data.shape_keys.key_blocks[1:]:
            k.value = 0.0
bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)
print("SAVED", bpy.data.filepath)
