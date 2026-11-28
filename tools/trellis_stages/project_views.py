# Paint a Pixal3D model with the very pictures it was built from, so the colours sit exactly on the shape (Hayden:
# "making sure the colors are aligning with the 3d model"). The generator guesses the shape and the paint separately,
# and the paint drifts (shirt white on the arm, eye colour beside the eye). Pixal3D's cameras are known (trellis.py:
# a 20 degree lens 3.119 m away, front at -Y, side at +X, back at +Y), so each picture is projected back through its
# camera. Every point takes its colour from the pictures that see it head-on (weighted by how squarely it faces each
# camera, and only where nothing is in the way: a ray to the camera); points no picture sees well (under the arms,
# the top of the head, between the legs) keep the generator's paint. The result is baked into the model's own UVs.
#   blender -b --python project_views.py -- <trellis.glb> <views dir with front/side/back.png> <out.glb>
#       [turn degrees, default 180: Pixal3D models come in facing away] [max faces, default 60000] [texture px, 2048]
import bpy, math, sys
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
glb, views, out = a[0], a[1], a[2]
turn = float(a[3]) if len(a) > 3 else 180
max_faces = int(a[4]) if len(a) > 4 else 60000
size = int(a[5]) if len(a) > 5 else 2048
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.matrix_world = Matrix.Rotation(math.radians(turn), 4, "Z") @ ob.matrix_world
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0002)
bpy.ops.object.mode_set(mode="OBJECT")
if len(me.polygons) > max_faces * 1.2:
    dm = ob.modifiers.new("Lighter", "DECIMATE")
    dm.ratio = max_faces / len(me.polygons)
    bpy.ops.object.modifier_apply(modifier="Lighter")
    me = ob.data
print("PROJECT mesh", len(me.vertices), "points", len(me.polygons), "faces")

d = 3.119
fov = 0.3490658503988659
cams = {"front": Matrix([[1, 0, 0, 0], [0, 0, -1, -d], [0, 1, 0, 0], [0, 0, 0, 1]]),
        "side": Matrix([[0, 0, 1, d], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1]]),
        "back": Matrix([[-1, 0, 0, 0], [0, 0, 1, d], [0, 1, 0, 0], [0, 0, 0, 1]])}
# The other side (Bruno, Nov 28 2026: no picture saw one side, so it kept the generator's white smears). side2.png is
# a picture from -X, facing right; side.png flipped left to right does for a character that's much the same both sides.
import os
if os.path.exists(f"{views}/side2.png"):
    cams["side2"] = Matrix([[0, 0, -1, -d], [-1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1]])
bvh = BVHTree.FromObject(ob, bpy.context.evaluated_depsgraph_get())
t = math.tan(fov / 2)
orig_uv = me.uv_layers.active.name
# A picture never paints its background onto the body (Dash, Nov 28 2026): where a picture doesn't line up exactly
# with the shape (a side view Qwen framed a little differently), points near the outline land on the light grey
# backdrop and came out white-grey. Such a point takes nothing from that picture.
import numpy as np


def backdrop(name):
    im = bpy.data.images.load(f"{views}/{name}.png")
    w_, h_ = im.size
    px = np.empty(w_ * h_ * 4, np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(h_, w_, 4)[..., :3]
    k = 12
    bg = np.median(np.concatenate([px[:k, :k].reshape(-1, 3), px[:k, -k:].reshape(-1, 3),
                                   px[-k:, :k].reshape(-1, 3), px[-k:, -k:].reshape(-1, 3)]), 0)
    bpy.data.images.remove(im)
    # and not near it either: a few pixels round every bit of backdrop count as backdrop too, since a picture that's
    # slightly off puts the body's edge points just outside its own outline
    near = np.abs(px - bg).max(2) < 0.06
    r = 5
    pad = np.pad(near, r)
    grown = np.zeros_like(near)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            grown |= pad[r + dy:r + dy + near.shape[0], r + dx:r + dx + near.shape[1]]
    return grown, bg


for name, M in cams.items():
    cpos = M.translation
    inv = M.inverted()
    pic, bg = backdrop(name)               # pic: where the backdrop is (grown a little)
    ph, pw = pic.shape[:2]
    on_bg = 0
    # where each point lands in the picture (a UV layer per picture)
    lay = me.uv_layers.new(name="P_" + name)
    for loop in me.loops:
        p = inv @ me.vertices[loop.vertex_index].co
        lay.data[loop.index].uv = (0.5 + 0.5 * (p.x / -p.z) / t, 0.5 + 0.5 * (p.y / -p.z) / t)
    # how much each point trusts this picture: facing the camera squarely, and nothing in the way
    att = me.attributes.new("W_" + name, "FLOAT", "POINT")
    seen = facing = 0
    for v in me.vertices:
        to_cam = cpos - v.co
        dist = to_cam.length
        to_cam.normalize()
        f = v.normal.dot(to_cam)
        w = 0.0
        if f > 0.2:
            facing += 1
            # the generated surface is bumpy, so a ray grazes its own bumps for the first few cm: start 5 cm out
            hit = bvh.ray_cast(v.co + to_cam * 0.05, to_cam, dist)
            p_ = inv @ v.co
            ux = int((0.5 + 0.5 * (p_.x / -p_.z) / t) * pw)
            uy = int((0.5 + 0.5 * (p_.y / -p_.z) / t) * ph)
            if hit[0] is None and 0 <= ux < pw and 0 <= uy < ph and pic[uy, ux]:
                on_bg += 1
            elif hit[0] is None:
                # only a fairly square-on look counts much (Nov 28, Bruno, Dash and Rex): the further a picture looks
                # at a surface from the side, the further a small misfit moves its colours, so slanted looks smeared
                # the edges of parts across each other; the generator's own paint is good there
                k = min(1.0, max(0.0, (f - 0.45) / 0.4))
                w = (k * k * (3 - 2 * k)) ** 2
                seen += 1
        att.data[v.index].value = w
    print("PROJECT", name, "faces it", facing, "sees", seen, "of", len(me.vertices), "points,", on_bg, "on its backdrop")

# the bake material: generator paint where no picture sees well, the pictures' weighted mix everywhere else
mat = me.materials[0]
nt = mat.node_tree
old_tex = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
old_img = old_tex.image
N = nt.nodes
L = nt.links
uv0 = N.new("ShaderNodeUVMap"); uv0.uv_map = orig_uv
L.new(uv0.outputs[0], old_tex.inputs[0])
acc = None
wsum = None
for name in cams:
    tex = N.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(f"{views}/{name}.png")
    tex.extension = "EXTEND"
    uvn = N.new("ShaderNodeUVMap"); uvn.uv_map = "P_" + name
    L.new(uvn.outputs[0], tex.inputs[0])
    w = N.new("ShaderNodeAttribute"); w.attribute_name = "W_" + name
    mul = N.new("ShaderNodeVectorMath"); mul.operation = "SCALE"
    L.new(tex.outputs[0], mul.inputs[0]); L.new(w.outputs["Fac"], mul.inputs["Scale"])
    if acc is None:
        acc, wsum = mul.outputs[0], w.outputs["Fac"]
    else:
        add = N.new("ShaderNodeVectorMath"); add.operation = "ADD"
        L.new(acc, add.inputs[0]); L.new(mul.outputs[0], add.inputs[1]); acc = add.outputs[0]
        ws = N.new("ShaderNodeMath"); ws.operation = "ADD"
        L.new(wsum, ws.inputs[0]); L.new(w.outputs["Fac"], ws.inputs[1]); wsum = ws.outputs[0]
safe = N.new("ShaderNodeMath"); safe.operation = "MAXIMUM"; safe.inputs[1].default_value = 1e-4
L.new(wsum, safe.inputs[0])
div = N.new("ShaderNodeVectorMath"); div.operation = "DIVIDE"
L.new(acc, div.inputs[0])
comb = N.new("ShaderNodeCombineXYZ")
for i in range(3):
    L.new(safe.outputs[0], comb.inputs[i])
L.new(comb.outputs[0], div.inputs[1])
# The pictures' share is their weight, up to all of it; the rest is the generator's own paint (Dash's white-grey sides
# turned out to be the pictures' backdrop, not the generator's paint, which is good)
k = N.new("ShaderNodeMath"); k.operation = "MINIMUM"; k.inputs[1].default_value = 1.0
L.new(wsum, k.inputs[0])
mix = N.new("ShaderNodeMix"); mix.data_type = "RGBA"
L.new(k.outputs[0], mix.inputs["Factor"])
L.new(old_tex.outputs[0], mix.inputs[6])
L.new(div.outputs[0], mix.inputs[7])
emit = N.new("ShaderNodeEmission")
L.new(mix.outputs[2], emit.inputs[0])
outn = next(n for n in N if n.type == "OUTPUT_MATERIAL")
bsdf_link = list(outn.inputs["Surface"].links)
bsdf = bsdf_link[0].from_node if bsdf_link else None
L.new(emit.outputs[0], outn.inputs["Surface"])
new_img = bpy.data.images.new("projected", size, size)
tgt = N.new("ShaderNodeTexImage"); tgt.image = new_img
L.new(uv0.outputs[0], tgt.inputs[0])
for n in N:
    n.select = False
tgt.select = True
N.active = tgt
me.uv_layers.active = me.uv_layers[orig_uv]
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "GPU"
sc.cycles.samples = 1
sc.render.bake.margin = 8
bpy.ops.object.bake(type="EMIT")
new_img.filepath_raw = out.replace(".glb", "_texture.png")
new_img.file_format = "PNG"
new_img.save()
# put the ordinary material back with the new picture, drop the helper layers, and export
L.new(bsdf.outputs[0], outn.inputs["Surface"])
old_tex.image = new_img
for n in list(N):
    if n not in (old_tex, bsdf, outn, uv0):
        N.remove(n)
L.new(uv0.outputs[0], old_tex.inputs[0])
L.new(old_tex.outputs[0], bsdf.inputs["Base Color"])
for name in cams:
    me.uv_layers.remove(me.uv_layers["P_" + name])
    me.attributes.remove(me.attributes["W_" + name])
new_img.pack()
# back the way Pixal3D faced, so rig.py's facing step treats it like any Pixal3D model
ob.matrix_world = Matrix.Rotation(math.radians(-turn), 4, "Z")
bpy.ops.object.transform_apply(rotation=True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_cameras=False,
                          export_lights=False)
print("PROJECT done", out)
