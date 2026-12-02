# Quaternius Universal Animation Library (Standard, free)

By Quaternius (https://quaternius.com/packs/universalanimationlibrary.html), CC0 1.0 (see LICENSE). This copy is the
glTF from the itch.io download of 2025-06-10, as mirrored at github.com/J-Ponzo/gltf-universal-animation-library.

It sits outside the Godot project on purpose (Godot would import it as a scene). `tools/make_action_clips.gd` reads
it, retargets the clips the hero uses onto the hero's skeleton and writes them to
`Godot Project/my-world/models/characters/hero_actions.tres`.

The hero body rework (thread "Rework the player character model") retargets this same library for the walking,
running and other loops, so every move comes from one source and looks like one style.
