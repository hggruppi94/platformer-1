# Readies the Haunted House model (Hayden's pick, 5 Dec 2026) for the Void: the green smoke the picture had (round its
# foot and out of its chimney) was painted into the model, and Hayden wants the mist moving in the game instead
# (scripts/haunted_house.gd makes it), so the green faces at the very bottom and up past the dome are cut away. Then
# it's stood on the ground at the middle and scaled to the old house's height, its front (the door) facing +Z in Godot.
#   blender -b --python tools/prep_haunted_house.py -- <painted.glb> <out.glb> [height]
import bpy, bmesh, sys
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
HEIGHT = float(a[2]) if len(a) > 2 else 15.0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in meshes:
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
zs = [v.co.z for o in meshes for v in o.data.vertices]
z0, z1 = min(zs), max(zs)
H = z1 - z0


def green(o):
    # Each face's colour in its texture, read at its first corner: True where it's the smoke's bright green
    img = None
    for m in o.data.materials:
        if m and m.use_nodes:
            img = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
            if img:
                break
    if img is None or not o.data.uv_layers:
        return set()
    w, h = img.size
    px = img.pixels[:]
    uv = o.data.uv_layers.active.data
    out = set()
    for poly in o.data.polygons:
        u, v = uv[poly.loop_start].uv
        i = (min(h - 1, max(0, int(v * h))) * w + min(w - 1, max(0, int(u * w)))) * 4
        r, g, b = px[i:i + 3]
        if g > 0.3 and g > r * 1.4 and g > b * 1.05:
            out.add(poly.index)
    return out


cut = 0
for o in meshes:
    gr = green(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    gone = [f for f in bm.faces if f.index in gr and
            (f.calc_center_median().z < z0 + H * 0.14 or f.calc_center_median().z > z0 + H * 0.78)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    # Bits left floating where the smoke was cut (small loose pieces) go too
    bm.to_mesh(o.data)
    bm.free()
    cut += len(gone)
    o.data.update()
print("SMOKE faces cut", cut)

pts = [v.co.copy() for o in meshes for v in o.data.vertices]
lo = Vector([min(p[i] for p in pts) for i in range(3)])
hi = Vector([max(p[i] for p in pts) for i in range(3)])
# The middle of its body: what stands at the walls' height (a third to two thirds up)
body = [p for p in pts if lo.z + (hi.z - lo.z) * 0.3 < p.z < lo.z + (hi.z - lo.z) * 0.6]
cx = (min(p.x for p in body) + max(p.x for p in body)) / 2
cy = (min(p.y for p in body) + max(p.y for p in body)) / 2
k = HEIGHT / (hi.z - lo.z)
for o in meshes:
    for v in o.data.vertices:
        v.co = Vector(((v.co.x - cx) * k, (v.co.y - cy) * k, (v.co.z - lo.z) * k - 0.2))
    o.data.update()
pts = [v.co for o in meshes for v in o.data.vertices]
print("BOUNDS", tuple(round(min(p[i] for p in pts), 2) for i in range(3)), tuple(round(max(p[i] for p in pts), 2) for i in range(3)))
base = [p for p in pts if p.z < 2.0]
print("FOOT x %.1f..%.1f y %.1f..%.1f" % (min(p.x for p in base), max(p.x for p in base), min(p.y for p in base), max(p.y for p in base)))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False)
print("DONE", OUT)
