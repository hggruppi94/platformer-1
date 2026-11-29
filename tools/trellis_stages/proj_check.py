# Does a Pixal3D model line up with the pictures it was made from? Renders the raw model (its own texture) from the
# cameras trellis.py gave Pixal3D (a 20 degree lens, 3.119 m away: front at -Y, side at +X, back at +Y) at 1024 px,
# trying the model as it comes in and turned 90/180/270 degrees, so we can find the turn that lines up.
#   blender -b --python proj_check.py -- <trellis.glb> <out dir>
import bpy, math, sys
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
glb, out = a[0], a[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
sc.render.resolution_x = sc.render.resolution_y = 1024
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.8, 0.8, 0.8, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
sc.world = w
cam_d = bpy.data.cameras.new("cam")
cam_d.angle = 0.3490658503988659
cam = bpy.data.objects.new("cam", cam_d)
sc.collection.objects.link(cam)
sc.camera = cam
d = 3.119
poses = {"front": [[1, 0, 0, 0], [0, 0, -1, -d], [0, 1, 0, 0], [0, 0, 0, 1]],
         "side": [[0, 0, 1, d], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1]],
         "back": [[-1, 0, 0, 0], [0, 0, 1, d], [0, 1, 0, 0], [0, 0, 0, 1]]}
base = {o: o.matrix_world.copy() for o in meshes}
lo = Vector((1e9,) * 3)
hi = Vector((-1e9,) * 3)
for o in meshes:
    for c in o.bound_box:
        p = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, p))
        hi = Vector(map(max, hi, p))
print("BOUNDS", [round(x, 3) for x in lo], [round(x, 3) for x in hi])
for turn in (0, 90, 180, 270):
    R = Matrix.Rotation(math.radians(turn), 4, "Z")
    for o in meshes:
        o.matrix_world = R @ base[o]
    for v, M in poses.items():
        cam.matrix_world = Matrix(M)
        sc.render.filepath = f"{out}/check_{turn}_{v}.png"
        bpy.ops.render.render(write_still=True)
