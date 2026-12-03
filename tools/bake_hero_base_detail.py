# Baked detail on hero_base (Dec 3 2026), to see if it's still worth it for the AI-made models (Hayden: "not sure if
# its necessary anymore with the new creation pipeline. Test an asset and let me see the difference"). The AI friends'
# way (pf1-ai-rebuild tools/trellis_stages/remesh.py, 28 Nov): a normal map and AO from char_detail.py's recipes, baked
# into the body's own UV map (already called "Detail": one map, no overlaps) and added to the exported glb; no tint.
# Only the body (Skin, Top, Shorts): the face parts stay crisp, and the hairstyles share one "Hair" material across
# twenty meshes, which can't carry one mesh's maps.
#   blender -b source_art/characters/hero_base.blend --python tools/bake_hero_base_detail.py -- <out.glb> [size 2048]
import bpy, sys, os, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import char_detail as K  # noqa: E402

a = sys.argv[sys.argv.index("--") + 1:]
out = Path(a[0])
size = int(a[1]) if len(a) > 1 else 2048
t0 = time.time()
RECIPES = {"Skin": "skin", "Top": "cotton", "Shorts": "canvas"}
body = bpy.data.objects["hero_base"]
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for o in [o for o in bpy.data.objects if o.type == "EMPTY"]:
    bpy.data.objects.remove(o)
if rig.animation_data:
    rig.animation_data.action = None
for o in bpy.data.objects:
    if o.type == "MESH" and o.data.shape_keys:
        for k in o.data.shape_keys.key_blocks[1:]:
            k.value = 0.0
# Only the body in the bake: the twenty hairstyles and the face parts all sit on the head at once in the .blend, and
# their shadow baked into the skin (a black ear and dark blotches on the forehead on the first try)
for o in bpy.data.objects:
    if o.type == "MESH" and o is not body:
        o.hide_render = True
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.render.bake.use_selected_to_active = False
sc.render.bake.margin = 6
# char_detail's recipes live in build_friend_detail.py, which runs main() when loaded: only its definitions here
code = (HERE / "build_friend_detail.py").read_text(encoding="utf-8")
ns = {"__name__": "bfd", "__file__": str(HERE / "build_friend_detail.py")}
exec(compile(code[:code.rindex("main()")], "build_friend_detail.py", "exec"), ns)
spread = ns["_spread"](body, ["Skin"])
for m in body.data.materials:
    rec = ns["R"][RECIPES[m.name]]
    K.dress(m, lambda N, rec=rec: rec(N, spread))
maps = K.bake(body, rig, size=size, name="hero_base", ao_distance=0.025)
pngs = {k: K.save_png(im, out.parent / "_detail" / f"hero_base_{k}.png") for k, im in maps.items() if k != "tint"}
# the export with tools/export_hero_base.py's settings (the dressed materials export as before: the recipes only feed
# the bake), reloaded fresh so the bake's node changes don't reach it
bpy.ops.wm.open_mainfile(filepath=bpy.data.filepath)
for o in [o for o in bpy.data.objects if o.type == "EMPTY"]:
    bpy.data.objects.remove(o)
r2 = next(o for o in bpy.data.objects if o.type == "ARMATURE")
if r2.animation_data:
    r2.animation_data.action = None
for o in bpy.data.objects:
    if o.type == "MESH" and o.data.shape_keys:
        for k in o.data.shape_keys.key_blocks[1:]:
            k.value = 0.0
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", use_renderable=True, export_apply=False,
    export_cameras=False, export_lights=False, export_yup=True, export_animations=True, export_morph=True,
    export_morph_normal=True, export_optimize_animation_size=True, export_optimize_animation_keep_anim_armature=False)
js, binc = K._read_glb(out)
js.setdefault("samplers", []).append({"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071})
smp = len(js["samplers"]) - 1
tex = {}
for key in ("normal", "ao"):
    data = Path(pngs[key]).read_bytes()
    binc += b"\0" * (-len(binc) % 4)
    js["bufferViews"].append({"buffer": 0, "byteOffset": len(binc), "byteLength": len(data)})
    binc += data
    js["images"].append({"name": f"detail_{key}", "mimeType": "image/png", "bufferView": len(js["bufferViews"]) - 1})
    js["textures"].append({"sampler": smp, "source": len(js["images"]) - 1})
    tex[key] = len(js["textures"]) - 1
js["buffers"][0]["byteLength"] = len(binc)
for m in js["materials"]:
    if m.get("name") in RECIPES:
        m["normalTexture"] = {"index": tex["normal"]}
        m["occlusionTexture"] = {"index": tex["ao"]}
K._write_glb(out, js, binc)
print("DONE", out, os.path.getsize(out), "bytes,", round(time.time() - t0), "s")
