# Dash: where it stopped (Nov 28 2026, 20:03 UTC, paused for Hayden's games)

Done:
- `dash_ref.png`: Dash cropped from Sofi's cast picture (source_art/reference/world/town - cast in front of the castle.webp).
- `front_s1..3.png`: Qwen fronts in Nina's style (arms down). `front_apose_s1..2.png`: arms out; `front.png` is
  `front_apose_s1.png`. It's a T-pose, not Nina's A-pose, so Nina's rig joints won't fit: make new ones for the json.
- `side_s1.png`: right side (facing left). `pose_side2.png`: Nina's side flipped, the pose guide for the left side.

To do, in order (one GPU job at a time; check nvidia-smi first):
1. Start ComfyUI without a browser: `python_embeded\python.exe -s ComfyUI\main.py --windows-standalone-build
   --disable-auto-launch`. Make `side2` (left side, facing right; guide `pose_side2.png`) and `back` (guide
   nina_qwen2/back.png) with qwen_edit.py, same descriptions as the side. Pick and copy to side.png, side2.png, back.png.
2. Stop ComfyUI. `python trellis.py front.png <dir> pixal3d-multi` (Pixal3D uses front, side and back).
3. Keep trellis.glb as trellis_raw.glb; `project_views.py` (Blender 4.5) paints from all four pictures (side2 now counts).
4. `tools/trellis_characters/dash_qwen.json` from bruno_qwen.json: new joints for the T-pose front, parts (Skin, Hair,
   Cap, Glasses, Hoodie, Shorts, Socks, Shoes, Face), then `trellis_character.py dash_qwen rig`.
5. If he faces away in Godot, `turn.py` 180. Then `remesh.py` with recipes and a clean list (Hoodie, Shorts, Cap).
6. Godot side by side with Nina and Bruno, pictures on the page, commit.
