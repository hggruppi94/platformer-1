# hero_base: the player hero's one master body (Dec 2 2026)

Hayden picked the boy base (seed 3) as the master body for every hero. Girl or boy comes from the sliders, face, hair and
clothes. Built from `previews/rebuild_all/trellis/hero_boy_qwen/rigged_remesh.blend` (Pixal3D, rig, remesh: see
`tools/trellis_characters/hero_boy_qwen.json`) into `previews/rebuild_all/trellis/hero_base_qwen/`. Blender 5.3, CPU only.

1. `blender -b <boy rigged_remesh.blend> --python hb_uv.py -- <scratch>/hb_uv.npy` gives the UV triangles of each part.
2. `blender -b <boy rigged_remesh.blend> --python hb_build.py -- <out>` (run once to write `nose_patch_uv.json`).
3. `python hb_tex.py <out> <scratch>` paints the dark specks out of the tee and shorts, and repaints the old nose's
   light and shade on the mesh (the face's UV islands are small and scattered, so texture-space fills leave seams).
4. `hb_build.py` again (it packs the fixed texture): crotch weights smoothed (0.12..0.56 m, 400 rounds, arms left
   alone), the face filled smooth with a 1 cm soft button nose, the shape keys, the walk check, `posetest.json`,
   `hero_base.blend` and `hero_base.glb`.
5. `blender -b <out>/hero_base.blend --python hb_sheet.py -- <out>` re-exports the glb without constant channels (no
   scale tracks, so a bone-scale slider isn't reset each frame) and renders `sheet/`.

Shape keys (Godot blend shapes): `girl` 0..1, `build` -1..1, `cheeks`, `jaw`, `nose`, `chin` -1..1.
Leg length is a bone scale: `thigh.L`/`thigh.R` scaled along their length (y), the shin and foot inherit it, and the
character is raised by `0.358 * (scale - 1)` m so the feet stay on the floor. Head size is the game's own bone scale.
