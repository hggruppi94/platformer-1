# Faction kids v3: rebuilt in 3D from Hayden's picked pictures (Dec 5 2026)

Not in the game yet: for Hayden to look at first. GLBs on the PC: ai3d_out\faction_leaders\<name>_v3\<name>_ai.glb.

Pictures (base64 JPGs, ~1600 px; decode with `base64 -d`):
- render_<name>_v3.jpg.b64: the picked picture, then the 3D model front, 3/4, side, back, and the picture's face beside the 3D face.
- views_<name>_v3.jpg.b64: the picked picture and the fresh side/back views made from it (two seeds each).
- poses_v3.jpg.b64: the rig's pose test (from behind), firefly, moth A, moth B.

How: the picked picture itself is the front; Qwen side and back views from it; Pixal3D multi-view at 1536 / 25 steps, two
seeds each, better shape kept; colours projected back with project_views_v3.py (face from the picture's front only,
side pictures off the wing tips, wing tips outside the picture trimmed); moth A made one smooth skin first
(solid_skin.py) so its fur paints cleanly; rigged with the friends' moves, turned to face front, smoothed, no baked detail.
