# A remade prop that keeps its old shape and only gets new paint (Dec 2 2026: props that image-to-3D can't build well:
# long ones seen from the side, 3/4 views, thin pieces, and the pumpkin that came out blotchy three times). The old
# mesh, its UVs, normal map and AO stay exactly as they are; only its colour picture is painted again:
#   1. prep: the old prop is centred and sized into the same cameras project_views.py uses (a 20 degree lens 3.119 m
#      away: front from -Y, side from +X, the other side from -X, back from +Y) and drawn from each of them on plain grey
#      (render_front.png, render_side.png, render_side2.png, render_back.png). A finely cut copy (norm.glb) carries the
#      old colour picture for project_views to start from.
#   2. Qwen-Image-Edit repaints each drawing in the game's style, keeping its outline (front.png, side.png...).
#   3. project_views.py paints norm.glb from those pictures, baked into the old UVs.
#   4. finish: the old prop with that picture in place of its old colour, same node and material names.
#   blender -b --python texture_remake.py -- prep <old.glb> <dir>
#   blender -b --python texture_remake.py -- finish <old.glb> <dir> <out.glb>
import bpy, sys, math, os, json
import numpy as np
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
MODE, OLD, DIR = a[0], a[1], a[2]
D = 3.119
FOV = 0.3490658503988659
CAMS = {"front": ((0, -D, 0), (math.radians(90), 0, 0)),
        "side": ((D, 0, 0), (math.radians(90), 0, math.radians(90))),
        "side2": ((-D, 0, 0), (math.radians(90), 0, math.radians(-90))),
        "back": ((0, D, 0), (math.radians(90), 0, math.radians(180)))}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=OLD)
ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
for o in list(bpy.context.scene.objects):
    if o != ob and o.type != "MESH":
        mw = ob.matrix_world.copy()
        if ob.parent == o:
            ob.parent = None
            ob.matrix_world = mw
mat = ob.data.materials[0]
nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
base_links = bsdf.inputs["Base Color"].links
base_tex = None
if base_links:
    n = base_links[0].from_node
    # the colour picture may come through a multiply (glTF's vertex colour) or straight
    while n and n.type != "TEX_IMAGE" and n.inputs and any(i.links for i in n.inputs):
        n = next(i.links[0].from_node for i in n.inputs if i.links)
    base_tex = n if n and n.type == "TEX_IMAGE" else None

if MODE == "prep":
    os.makedirs(DIR, exist_ok=True)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    co = np.array([v.co[:] for v in ob.data.vertices])
    lo, hi = co.min(0), co.max(0)
    centre = (lo + hi) / 2
    k = 0.9 / float((hi - lo).max())
    json.dump({"centre": centre.tolist(), "k": k}, open(os.path.join(DIR, "norm.json"), "w"))
    ob.matrix_world = Matrix.Scale(k, 4) @ Matrix.Translation(Vector(-centre))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # only the colour picture, lit plainly, for the drawings and for project_views to start from
    for n in list(nt.nodes):
        if n not in (bsdf, base_tex) and n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    if base_tex:
        nt.links.new(base_tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    # its glow picture is gone with the rest, and glTF leaves the glow strength at 1 on a white default: everything glows
    bsdf.inputs["Emission Strength"].default_value = 0.0
    bsdf.inputs["Metallic"].default_value = 0.0
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = sc.render.resolution_y = 1024
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.62, 0.62, 0.64, 1); bg.inputs[1].default_value = 1.0
    sc.world = w
    for rot, e in (((50, 0, -30), 2.2), ((60, 0, 140), 1.0), ((-60, 0, 30), 0.6)):
        s = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); s.data.energy = e
        s.rotation_euler = [math.radians(x) for x in rot]; sc.collection.objects.link(s)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
    cam.data.angle = FOV
    sc.camera = cam
    for name, (loc, rot) in CAMS.items():
        cam.location = loc
        cam.rotation_euler = rot
        sc.render.filepath = os.path.join(DIR, "render_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    # a finely cut copy, so project_views' per-point weights follow the shape closely; the cut keeps the UVs, so its
    # baked picture fits the old mesh as it is
    faces = len(ob.data.polygons)
    levels = max(0, min(4, int(math.log(max(1, 30000 / max(faces, 1)), 4))))
    if levels:
        sub = ob.modifiers.new("cut", "SUBSURF")
        sub.subdivision_type = "SIMPLE"; sub.levels = levels; sub.render_levels = levels
        bpy.ops.object.modifier_apply(modifier="cut")
    for o in list(sc.objects):
        if o != ob:
            bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=os.path.join(DIR, "norm.glb"), export_format="GLB", export_cameras=False,
                              export_lights=False)
    print("REMAKE prep", OLD, "faces", faces, "cut x", 4 ** levels, "k", round(k, 3), "colour", base_tex.image.name if base_tex else None, base_tex.image.size[:] if base_tex else None)

elif MODE == "finish":
    OUT = a[3]
    pic = bpy.data.images.load(os.path.join(DIR, "painted_texture.png"))
    pic.colorspace_settings.name = "sRGB"
    pic.pack()
    if base_tex is None:
        base_tex = nt.nodes.new("ShaderNodeTexImage")
        nt.links.new(base_tex.outputs["Color"], bsdf.inputs["Base Color"])
    base_tex.image = pic
    pic.name = ob.name + "_remade_colour"
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_cameras=False, export_lights=False)
    print("REMAKE done", OUT)

