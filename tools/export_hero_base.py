# The player's hero, hero_base (Dec 3 2026): one body for girls and boys, shaped by sliders (shape keys) instead of
# two models. Built in the hero rework (branch claude/hero-rework: tools/trellis_stages/hero_base/) and kept here as
# source_art/characters/hero_base.blend:
#   - "hero_base": the body (materials Skin, Top, Shorts), 68,152 triangles, keys girl, build, cheeks, jaw, nose, chin
#   - the face parts, each its own mesh drawn onto the head, so the game shows the ones picked (scripts/hero.gd FACE):
#     Eyes Plain / Star / Shimmer, Lashes, Lashes Long, Brows, Mouth Smile / Grin, Teeth, Teeth Gap, Teeth Missing,
#     Tongue, Freckles, Crescent Mark, Plaster, Plaster Knee, Blush, Glow Blush; keys eye_size, eye_lids, eye_spacing,
#     smile, brow_raise, brow_thick, lopsided, plus the body's keys so they follow it
#   - the finished hairstyles, each its own mesh "Hair <Style>" (materials Hair and Hair Tie), skinned to the head and
#     its swing chain (hair_tail_*, hair_twin_L/R_*, hair_back_*), with a scalp cap under it
#   - NinaRig: the char_kit bones (so hero_actions.tres and Clothes fit it) plus "hair" and the swing chains, and 29
#     clips (idle, walk, run, sprint, jump, fall, land, crouch, crouch_walk, swim, tread, dive, climb, ledge_hang,
#     wall_slide, glide, push, ollie, grind, grab, bail, sit, sleep, talk, wave, dance, idle_look, aim_run, skate)
# Every shape key is exported at 0 (the game sets them), and the leftover import empties are dropped.
#   blender -b source_art/characters/hero_base.blend --python tools/export_hero_base.py -- <out.glb>
import bpy, sys

out = sys.argv[sys.argv.index("--") + 1]
for o in [o for o in bpy.data.objects if o.type == "EMPTY"]:
    bpy.data.objects.remove(o)
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
if rig.animation_data:
    rig.animation_data.action = None
for o in bpy.data.objects:
    if o.type == "MESH" and o.data.shape_keys:
        for k in o.data.shape_keys.key_blocks[1:]:
            k.value = 0.0
    o.hide_render = False
    o.hide_set(False)
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_renderable=True, export_apply=False,
    export_cameras=False, export_lights=False, export_yup=True, export_animations=True, export_morph=True,
    export_morph_normal=True, export_optimize_animation_size=True, export_optimize_animation_keep_anim_armature=False)
print("EXPORT done", out)
