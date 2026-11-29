# After rig: give a character clear, dark eyes. A 3D generator often bakes the iris washed out (pale grey, a red
# tinge from the hair beside it), which reads as a blank stare from play distance. This finds each eye (the whitest
# bits of texture on the front of the head, next to something dark), then repaints the texture under the faces round
# it: whites stay white, the rest is pushed to the json's "iris" colour by brightness, darkest to black (the pupil).
#   blender -b rigged.blend --python eyes.py -- <character json> <out dir>
import bpy, json, sys
from pathlib import Path
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
CFG, OUT = json.load(open(a[0])), a[1]
IRIS = np.array(CFG.get("iris", [92, 52, 28]), float) / 255.0       # warm brown, like Sofi's Nina
R = CFG.get("eye_radius", 0.035)                                     # metres round each eye's middle

ob = bpy.data.objects["Nina"]
me = ob.data
img = None
for m in me.materials:
    for n in (m.node_tree.nodes if m and m.use_nodes else []):
        if n.type == "TEX_IMAGE" and n.image:
            img = n.image
            break
    if img:
        break
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
uv = me.uv_layers.active.data

# each face's colour and middle (the rest pose)
cen = np.array([p.center[:] for p in me.polygons])
nrm = np.array([p.normal[:] for p in me.polygons])
col = np.zeros((len(me.polygons), 3))
for i, p in enumerate(me.polygons):
    u = np.mean([uv[li].uv[:] for li in p.loop_indices], 0)
    x, y = min(W - 1, int(u[0] * W)), min(H - 1, int(u[1] * H))
    col[i] = px[y, x, :3]
z0, z1 = cen[:, 2].min(), cen[:, 2].max()
top = cen[:, 2] > z0 + 0.7 * (z1 - z0)
front = nrm[:, 1] < -0.3                                             # she faces -Y
white = top & front & (col.min(1) > 0.75)
dark = top & front & (col.max(1) < 0.3)
# keep whites that sit beside something dark, then split them left and right of her middle
dk = cen[dark]
ok = np.array([dk.size and np.min(np.linalg.norm(dk - c, axis=1)) < 0.03 for c in cen[white]], bool)
wi = np.where(white)[0][ok]
eyes = []
for side in (-1, 1):
    s = wi[np.sign(cen[wi, 0]) == side]
    if len(s) >= 4:
        eyes.append(cen[s].mean(0))
print("EYES found", len(eyes), [np.round(e, 3).tolist() for e in eyes])
done = 0
for e in eyes:
    near = np.where(front & (np.linalg.norm(cen - e, axis=1) < R))[0]
    for fi in near:
        p = me.polygons[fi]
        tri = np.array([uv[li].uv[:] for li in p.loop_indices]) * [W, H]
        x0, y0 = np.floor(tri.min(0)).astype(int)
        x1, y1 = np.ceil(tri.max(0)).astype(int)
        for y in range(max(0, y0), min(H, y1 + 1)):
            for x in range(max(0, x0), min(W, x1 + 1)):
                c = px[y, x, :3]
                lum = float(c.mean())
                if lum > 0.72 and c.min() > 0.6:
                    continue                                         # the eye white and shine stay
                k = min(1.0, max(0.0, (lum - 0.12) / 0.5))
                px[y, x, :3] = IRIS * k                              # dark in the middle (pupil), brown round it
                done += 1
print("EYES repainted", done, "texels")
img.pixels[:] = px.ravel()
img.pack()
bpy.ops.wm.save_as_mainfile(filepath=OUT + "/rigged.blend")
rig = bpy.data.objects["NinaRig"]
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
rig.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT + "/rigged.glb", export_format="GLB", use_selection=True,
                          export_animations=True, export_cameras=False, export_lights=False)
