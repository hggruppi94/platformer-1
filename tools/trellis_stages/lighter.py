# A lighter copy of a rigged character for the game: the mesh cut to N triangles with Blender's collapse (it keeps the
# UVs, so the texture is unchanged, and blends each kept point's bone weights), same rig and animations.
#   blender -b rigged.blend --python lighter.py -- <out.glb> [triangles, default 20000]
import bpy, sys

a = sys.argv[sys.argv.index("--") + 1:]
out, target = a[0], int(a[1]) if len(a) > 1 else 20000
ob = bpy.data.objects["Nina"]
rig = bpy.data.objects["NinaRig"]
def tri_count():
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


start = tri_count()
for _ in range(4):                                          # collapse stops short on seams; go round again
    if tri_count() <= target * 1.05:
        break
    dm = ob.modifiers.new("Lighter", "DECIMATE")
    dm.ratio = target / tri_count()
    bpy.context.view_layer.objects.active = ob
    while ob.modifiers[0].name != "Lighter":                 # before the armature, so the rest shape is cut
        bpy.ops.object.modifier_move_up(modifier="Lighter")
    bpy.ops.object.modifier_apply(modifier="Lighter")
print("LIGHTER", start, "->", tri_count(), "triangles")
# the texture at 2048 (the game sees her small; 4096 is most of the file)
for im in bpy.data.images:
    if im.size[0] > 2048:
        im.scale(2048, 2048)
        im.pack()
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
rig.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_animations=True,
                          export_cameras=False, export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=out.replace(".glb", ".blend"), copy=True)
