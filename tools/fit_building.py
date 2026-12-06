# Fits an AI-made building model to its building in the game (4 Dec 2026, Hayden's building picks; the game side is
# scripts/building_models.gd). Two steps, both in Blender, both reading Godot Project/my-world/models/buildings/
# boxes.json (written by tools/dump_buildings.gd: each building's walls, doorway and kind):
#
#   blender -b --python tools/fit_building.py -- box <res path of the model> <out box.glb>
#       A plain box the size the model should fill: the walls plus room for eaves, porch and steps, and the roof and
#       steeple above. prop_remesh.py (the AI prop pipeline) fits the model into it axis by axis, as for any prop.
#   blender -b --python tools/fit_building.py -- door <res path of the model> <remeshed.glb> <out.glb>
#       Cuts the doorway through a walk-in building's model where its walls' doorway is, so you see in and walk in
#       through an open door (the walls you bump into are still the old ones). Other buildings are copied as they are.
#
# Sizes are Godot's (the front +Z, up +Y); glTF import and export turn them into Blender's and back.
import bpy, json, sys
from pathlib import Path
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
MODE, KEY = a[0], a[1]
ROOT = Path(__file__).resolve().parent.parent / "Godot Project" / "my-world"
B = json.load(open(ROOT / "models" / "buildings" / "boxes.json", encoding="utf-8"))[KEY]
SX, SY, SZ = B["size"]

# How far past its walls each kind of building's model reaches: (sides, front, back, above the walls). A walk-in
# building's model must sit just outside its walls (its room is inside them); a shop's can come in a little.
REACH = {"walk_in": (0.6, 1.6, 0.4, 3.2), "shop": (0.4, 1.4, 0.3, 3.0), "dome": (0.3, 0.6, 0.3, 0.0)}
# Taller tops than the kind's: steeples, cupolas, a clock tower, a giant bottle, a telescope
# A building whose flattened footprint is tight (the Dance Studio stands at the foot of the rolling ground, with only
# half a metre of flat ground round its walls) keeps its model inside that margin.
REACH_OF = {"Dance Studio": (0.4, 0.4, 0.3, 3.0)}
EXTRA_UP = {"Earth Town Hall": 6.0, "School": 3.0, "Fire Station": 1.5, "Town Hall": 6.0, "Potion Shop": 5.0,
            "Observatory": 5.0, "Dance Studio": 1.4, "Hollow Diner": 1.5, "Blastoff House": 1.0}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def godot_box(lo, hi, name):
    # A box from lo to hi in Godot's axes, as a Blender mesh (Godot x, y, z is Blender x, -z, y)
    me = bpy.data.meshes.new(name)
    vs = []
    for x in (lo[0], hi[0]):
        for y in (lo[1], hi[1]):
            for z in (lo[2], hi[2]):
                vs.append((x, -z, y))
    fs = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    me.from_pydata(vs, [], fs)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


if MODE == "box":
    clear()
    side, front, back, up = REACH_OF.get(B["building"], REACH[B["kind"]])
    top = SY + up + EXTRA_UP.get(B["building"], 0.0)
    name = Path(KEY).stem
    ob = godot_box((-SX / 2 - side, 0.0, -SZ / 2 - back), (SX / 2 + side, top, SZ / 2 + front), name)
    m = bpy.data.materials.new(name)
    ob.data.materials.append(m)
    bpy.ops.export_scene.gltf(filepath=a[2], export_format="GLB", use_selection=False)
    print("BOX", name, round(SX + 2 * side, 2), round(top, 2), round(SZ + front + back, 2))
elif MODE == "door":
    clear()
    bpy.ops.import_scene.gltf(filepath=a[2])
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    dw, dh = B["door"]
    if dw > 0 and meshes:
        dx, dy, dz = B["door_at"]
        # From just inside the wall out past the front of everything (steps, porch), a little bigger than the doorway
        lo_c, hi_c = (dx - dw / 2 - 0.05, -0.5, dz - 0.6), (dx + dw / 2 + 0.05, dh + 0.05, dz + 6.0)
        cut = godot_box(lo_c, hi_c, "Doorway")
        before = {ob.name: ob.data.copy() for ob in meshes}
        for ob in meshes:
            n0 = len(ob.data.polygons)
            mod = ob.modifiers.new("Doorway", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.solver = "EXACT"
            mod.object = cut
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.modifier_apply(modifier="Doorway")
            # An image-to-3D mesh full of holes can come out of the boolean mostly gone (the Bakery's did, 5 Dec 2026):
            # then the doorway is made by taking out the faces that stand in it instead
            if len(ob.data.polygons) < n0 * 0.8:
                ob.data = before[ob.name]
                import bmesh
                bm = bmesh.new()
                bm.from_mesh(ob.data)
                mw = ob.matrix_world
                gone = []
                for fc in bm.faces:
                    c = mw @ fc.calc_center_median()
                    gx, gy, gz = c.x, c.z, -c.y  # Blender (Z up, front -Y) to Godot (Y up, front +Z)
                    if lo_c[0] < gx < hi_c[0] and lo_c[1] < gy < hi_c[1] and lo_c[2] < gz < hi_c[2]:
                        gone.append(fc)
                bmesh.ops.delete(bm, geom=gone, context="FACES")
                bm.to_mesh(ob.data)
                bm.free()
                print("DOOR faces taken out of", ob.name, len(gone), "(the boolean ate", n0, "faces)")
        bpy.data.objects.remove(cut)
        print("DOOR cut", B["building"], dw, dh)
    bpy.ops.export_scene.gltf(filepath=a[3], export_format="GLB", use_selection=False)
    print("FIT done", a[3])
