# Readies the Portal to Earth's mossy rim (Hayden's pick crack_home2_try4, 6 Dec 2026) for the crack in the Void that
# goes home (scripts/portal.gd, scripts/crack.gd). The picture was an oval of moss and roots split by a glowing crack;
# the game already has its own crack (the shaft you fall down, the shimmer at the bottom), so only the rim is wanted:
#   - the glowing faces (the swirl and the light in the split) are cut away, leaving the moss either side of a gap,
#   - the mesh is thinned to a game-sized count,
#   - it's turned so the gap runs along x (the crack's own axis) and scaled so the gap is as long as the crack,
#   - it's stood so the moss's top is a little above the ground, the rest sunk into it.
#   blender -b --python tools/prep_crack_rim.py -- <pixal3d.glb> <out.glb> [gap length m] [top view.png]
import bpy, bmesh, math, sys
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
GAP = float(a[2]) if len(a) > 2 else 7.4          # crack.gd: 2 * LENGTH * R
SHOT = a[3] if len(a) > 3 else ""
TRIS = 24000
TOP = 0.22                                       # the moss's top over the ground

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in meshes:
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    o.parent = None


def tex(o):
    for m in o.data.materials:
        if m and m.use_nodes:
            img = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
            if img:
                return img
    return None


def glowing(o):
    # The split's light: bright and warm or bright and blue, never the moss's green or the roots' brown
    img = tex(o)
    if img is None or not o.data.uv_layers:
        return set()
    w, h = img.size
    px = img.pixels[:]
    uv = o.data.uv_layers.active.data
    out = set()
    for poly in o.data.polygons:
        r = g = b = 0.0
        for li in poly.loop_indices:
            u, v = uv[li].uv
            i = (min(h - 1, max(0, int(v * h))) * w + min(w - 1, max(0, int(u * w)))) * 4
            r += px[i]; g += px[i + 1]; b += px[i + 2]
        n = len(poly.loop_indices)
        r, g, b = r / n, g / n, b / n
        bright = max(r, g, b)
        if bright > 0.62 and not (g > r * 1.15 and g > b * 1.15):
            out.add(poly.index)
    return out


# Thin it first (Pixal3D's mesh is far too heavy), then find the light in the split
total = sum(len(o.data.polygons) for o in meshes)
for o in meshes:
    m = o.modifiers.new("Thin", "DECIMATE")
    m.ratio = min(1.0, TRIS / max(1, total))
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="Thin")
gap_pts = []
cut = 0
for o in meshes:
    gl = glowing(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    gone = [f for f in bm.faces if f.index in gl]
    gap_pts += [f.calc_center_median().copy() for f in gone]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    cut += len(gone)
print("GLOW faces cut", cut)

# The gap's direction on the ground (Blender's x-y plane): its longest spread
cx = sum(p.x for p in gap_pts) / len(gap_pts)
cy = sum(p.y for p in gap_pts) / len(gap_pts)
sxx = sum((p.x - cx) ** 2 for p in gap_pts)
syy = sum((p.y - cy) ** 2 for p in gap_pts)
sxy = sum((p.x - cx) * (p.y - cy) for p in gap_pts)
ang = 0.5 * math.atan2(2 * sxy, sxx - syy)
turn = Matrix.Rotation(-ang, 4, "Z") @ Matrix.Translation((-cx, -cy, 0))
along = sorted((turn @ p).x for p in gap_pts)
# The gap's length, from its ends (the outermost few percent are stray specks)
k = max(1, len(along) // 40)
length = along[-k] - along[k]
s = GAP / length
for o in meshes:
    o.data.transform(turn)
# The picture was drawn from above at an angle, so the slab came out tilted and very deep (5 m once scaled; in the game
# only one end poked out of the ground). Level its mossy top (a plane fitted to the faces looking up, taken off as a
# shear) and squash it to about a metre thick, so it lies on the ground like a mat.
ups = [(o.matrix_world @ p.center) for o in meshes for p in o.data.polygons if p.normal.z > 0.7]
n = len(ups)
mx, my, mz = sum(p.x for p in ups) / n, sum(p.y for p in ups) / n, sum(p.z for p in ups) / n
sxx = sum((p.x - mx) ** 2 for p in ups); syy = sum((p.y - my) ** 2 for p in ups)
sxy = sum((p.x - mx) * (p.y - my) for p in ups)
sxz = sum((p.x - mx) * (p.z - mz) for p in ups); syz = sum((p.y - my) * (p.z - mz) for p in ups)
det = sxx * syy - sxy * sxy
ga = (sxz * syy - syz * sxy) / det
gb = (syz * sxx - sxz * sxy) / det
print("LEVELLED slope x %.3f y %.3f" % (ga, gb))
for o in meshes:
    for v in o.data.vertices:
        v.co.z -= ga * v.co.x + gb * v.co.y
zs = sorted(v.co.z for o in meshes for v in o.data.vertices)
hi_z, lo_z = zs[int(len(zs) * 0.97)], zs[int(len(zs) * 0.03)]
THICK = 1.0 / s                                   # about a metre once scaled
for o in meshes:
    for v in o.data.vertices:
        if v.co.z < hi_z:
            v.co.z = hi_z - (hi_z - v.co.z) * min(1.0, THICK / max(0.01, hi_z - lo_z))
zs = [v.co.z for o in meshes for v in o.data.vertices]
top = sorted(zs)[int(len(zs) * 0.97)]
for o in meshes:
    o.data.transform(Matrix.Translation((0, 0, TOP)) @ Matrix.Scale(s, 4) @ Matrix.Translation((0, 0, -top)))
    o.data.update()
pts = [v.co for o in meshes for v in o.data.vertices]
print("TURNED %.1f deg, scale %.2f" % (math.degrees(ang), s))
print("BOUNDS", tuple(round(min(p[i] for p in pts), 2) for i in range(3)), tuple(round(max(p[i] for p in pts), 2) for i in range(3)))
print("TRIS", sum(len(o.data.polygons) for o in meshes))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False)
print("DONE", OUT)

if SHOT:
    # A look straight down, for checking the gap lines up with x
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    bpy.context.scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(max(p.x for p in pts) - min(p.x for p in pts), max(p.y for p in pts) - min(p.y for p in pts)) * 1.1
    cam.location = (0, 0, 30)
    bpy.context.scene.camera = cam
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = sc.render.resolution_y = 600
    sc.render.filepath = SHOT
    bpy.ops.render.render(write_still=True)
