Faction leaders and kids in 3D (4 Dec 2026), made on Hayden's PC with the friends' recipe: front, right, left and back
pictures (Qwen, from each picked picture), align_views.py, Pixal3D multi-view, project_views.py (colours from the
pictures), rig.py (the friends' bones and moves: idle, walk, run, jump, wave, skate, fall), then remesh.py stopped
before its detail bake (scripts/remesh_nobake.py: AI-made characters get no baked detail since 3 Dec).

- turn_<name>.jpg.b64: the new turnarounds (Flicker = set A 8, firefly_kid = set B 3, moth_kid_a = set A 2,
  moth_kid_b = set B 2). Aurora, Blaze and Nyx's turnarounds are on handoff/faction-leader-tries-2.
- render_<name>.jpg.b64: the picked picture, then the model from the front, 3/4, side and back.
- configs/<name>.json: the trellis_characters config for each (rig joints in its front.png, named parts).
  Nyx's glowing star is the part "Star"; Flicker's and the firefly kid's tail-lights are "Glow".
- skateboard.glb.b64: Blaze's skateboard, a separate static prop (the only glb under 20 MB as base64).
- The character glbs (15-21 MB each) stay on the PC: C:\Users\hggru\Game_dev\ai3d_out\faction_leaders\<name>\<name>_ai.glb
Decode: base64 -d render_nyx.jpg.b64 > render_nyx.jpg
