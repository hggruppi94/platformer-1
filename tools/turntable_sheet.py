# A turntable sheet of a model for a picks page (6 Dec 2026, the unique houses' test street): the model from four
# sides (front, right, back, left) and a little above, side by side in one picture. CPU only (Blender's Workbench
# with the model's own texture colours), so it can run while the GPU does something else.
#   blender -b --python tools/turntable_sheet.py -- <model.glb> <out.png> [size of each view, px]
import bpy, math, os, sys, tempfile
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
PX = int(a[2]) if len(a) > 2 else 480

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
pts = [o.matrix_world @ v.co for o in bpy.context.scene.objects if o.type == "MESH" for v in o.data.vertices]
lo = Vector([min(p[i] for p in pts) for i in range(3)])
hi = Vector([max(p[i] for p in pts) for i in range(3)])
mid = (lo + hi) / 2
r = max((hi - lo).length / 2, 0.01)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "TEXTURE"
sc.display.shading.show_cavity = True
sc.render.resolution_x = sc.render.resolution_y = PX
sc.render.film_transparent = False
# A light grey backdrop like the pictures', and the plain view transform so the texture colours aren't dulled
sc.display.shading.background_type = "VIEWPORT"
sc.display.shading.background_color = (0.82, 0.82, 0.84)
sc.view_settings.view_transform = "Standard"
sc.view_settings.exposure = 0.6
sc.world = bpy.data.worlds.new("W") if sc.world is None else sc.world
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 50
shots = []
tmp = tempfile.mkdtemp()
# Pixal3D's models come in facing Blender's +Y, so the first shot (yaw 180) is the front, then round the sides
for k, yaw in enumerate([180, 270, 0, 90]):
    ang = math.radians(yaw)
    d = Vector((math.sin(ang), -math.cos(ang), 0.45)).normalized()
    cam.location = mid + d * r * 3.2
    cam.rotation_euler = (mid - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(tmp, f"v{k}.png")
    bpy.ops.render.render(write_still=True)
    shots.append(sc.render.filepath)
# Side by side, with Blender's own image API (no PIL in Blender's Python)
sheet = bpy.data.images.new("Sheet", PX * 4, PX)
px = [0.0] * (PX * 4 * PX * 4)
for k, f in enumerate(shots):
    im = bpy.data.images.load(f)
    src = list(im.pixels)
    for y in range(PX):
        row = src[y * PX * 4:(y + 1) * PX * 4]
        start = (y * PX * 4 + k * PX) * 4
        px[start:start + PX * 4] = row
sheet.pixels = px
sheet.filepath_raw = OUT
sheet.file_format = "PNG"
sheet.save()
print("SHEET", OUT)
