# After rig: smooth a generated character. Generators leave the surface lumpy (little dents and ridges) and the
# normals split, so she looks faceted. This relaxes the surface with Blender's Laplacian smooth (keeps her volume and
# outline; the UVs stay, so the texture is unchanged), then shades her smooth. The rig and weights are kept: the
# smoothing goes before the armature, on her rest shape.
#   blender -b rigged.blend --python smooth.py -- <out dir> [strength 0..2, default 1] [no-export]
import bpy, sys

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
k = float(a[1]) if len(a) > 1 else 1.0
ob = bpy.data.objects["Nina"]
rig = bpy.data.objects["NinaRig"]
bpy.context.view_layer.objects.active = ob
if k > 0:
    sm = ob.modifiers.new("Smoother", "LAPLACIANSMOOTH")
    sm.iterations = int(round(4 * k))
    sm.lambda_factor = 0.4 * k
    sm.lambda_border = 0.0                         # loose edges (hair tips, bow) keep their outline
    sm.use_volume_preserve = True
    sm.use_normalized = True
    while ob.modifiers[0].name != "Smoother":
        bpy.ops.object.modifier_move_up(modifier="Smoother")
    bpy.ops.object.modifier_apply(modifier="Smoother")
for p in ob.data.polygons:
    p.use_smooth = True
# sharp corners (the bow's folds, shoe soles) stay crisp; everything softer shades smooth
if hasattr(ob.data, "set_sharp_from_angle"):
    ob.data.set_sharp_from_angle(angle=1.05)
# a matte, soft-plastic finish: the generator's own roughness map is shiny in patches, and bright highlights show
# every little dent (Hayden: "Can we smooth her any more?")
ROUGH = float(a[2]) if len(a) > 2 and a[2] != "no-export" else 0.7
for m in ob.data.materials:
    if not (m and m.use_nodes):
        continue
    for n in m.node_tree.nodes:
        if n.type == "BSDF_PRINCIPLED":
            r = n.inputs["Roughness"]
            for l in list(r.links):
                m.node_tree.links.remove(l)
            r.default_value = ROUGH
            n.inputs["Metallic"].default_value = 0.0
            for l in list(n.inputs["Metallic"].links):
                m.node_tree.links.remove(l)
print("SMOOTHED strength", k, "roughness", ROUGH)
bpy.ops.wm.save_as_mainfile(filepath=OUT + "/rigged.blend")
if "no-export" not in a:
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT + "/rigged.glb", export_format="GLB", use_selection=True,
                              export_animations=True, export_cameras=False, export_lights=False)
