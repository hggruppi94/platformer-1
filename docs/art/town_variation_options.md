# Unique town houses and Void domes: how to make every one different (6 Dec 2026)

Handoff step 3 (docs/handoff_building_picks.md): every Stars Hollow house and every Void dome home should look like
its own, not a copy of its neighbour. Before building it, here's what's on GitHub, how it compares, and what the AI
path costs. Nothing has been installed or run for this.

## What there is to make unique

- **Stars Hollow:** the homes on Maple Lane in `tools/build_earth.gd` (Palmer, Hollis, Okafor, Larkspur, Quill,
  Pemberton, Bramblewood) and the homes on the green's south side. My Home is already on the list to be remade.
- **The Void:** the dome homes east of the lake in `tools/build_town.gd` (Nina's, Dash's, Melanie's, My House, Empty
  Home 2), all made by `dome_building()`. Nina's already has its picked model.

That's about 15 houses, so whatever we pick has to work house by house, and each must be repeatable (the same house
every rebuild).

## GitHub, checked 6 Dec 2026

| Project | What it is | Stars | Licence | Last push | Fits us? |
|---|---|---|---|---|---|
| [ranjian0/building_tools](https://github.com/ranjian0/building_tools) | Blender add-on: floors, walls, windows, doors, roofs, balconies from a floor plan | 1,550 | MIT | Sep 2026 | **Partly.** Good clean blockouts we could drive from a script, but plain boxy houses; the storybook look still has to come from the picture step |
| [Durman/BuildingNodes](https://github.com/Durman/BuildingNodes) | Blender node tree for facades from panels | 19 | none given (can't reuse its code) | Nov 2023 | No: no licence, quiet for 3 years |
| [TheJanusStream/symbios-shape](https://github.com/TheJanusStream/symbios-shape) | A CGA shape grammar engine | 1 | MIT | Nov 2026 | No: Rust, brand new, we'd have to wrap it |
| [yazici/procedural-structures-for-blender](https://github.com/yazici/procedural-structures-for-blender) | Reads CGA grammars in Blender | 9 | none given | Oct 2019 | No: no licence, abandoned |
| [marian42/wavefunctioncollapse](https://github.com/marian42/wavefunctioncollapse) | Infinite city from tiles (Unity) | 4,883 | MIT | Mar 2021 | No: a tile city, not single houses |

Everything else is a paid Blender add-on (PBG2, HouseCraft, Classical Building Generator) or a Townscaper fan tool.
Every open approach is the same idea underneath, Müller's **CGA shape grammar**: a house is a chain of choices (its
mass, then storeys, then the facade split, then windows, door and trim), each picked from a pool by rules, with a seed
per building so it comes out the same every time.

## What the AI path costs (measured on this PC this week)

- A picture try (Qwen, from a written design): about 1 minute of GPU each, 4 tries a house is about 5 minutes.
- Picture to 3D (Pixal3D): about 6.5 minutes (the Portal to Earth took 391 s today).
- Fitting (prop_remesh, fit_building, refit_walls): a couple of minutes, CPU only.
- **About 12 minutes of GPU a house, so about 3 hours for all ~15**, in turns with the other threads. Plus a picks
  round for Hayden, Sofi and Grayson: 4 tries per house is 60 pictures to choose from.

## Options

1. **Our own little grammar, then pictures, then 3D (recommended).** A table of part pools in one script: roof
   (gable, gambrel, hip, turret, crooked), storeys (1, 1.5, 2), porch (none, stoop, wraparound), siding (clapboard,
   shingle, stone, brick), a colour pair from the storybook palette, window style, door, chimney, one odd extra (a
   weathervane, a round window, a lean). Each house's family name is the seed, so each gets its own written design.
   The domes get their own pools (cap shape, bands, window shape, door shape, rooftop thing, colours). Each design
   goes through the same recipe as the picked buildings. Nothing to install, it matches the look of what's in now,
   and every house stays repeatable. Cost: about 3 hours of GPU in turns.
2. **Same grammar, but building_tools makes a blockout of each house first,** and the picture is drawn over a
   render of it. The shapes come out more controlled (exact storeys and roof lines that fit the walls), but it adds
   an install (needs Hayden's yes) and a step per house. Same GPU time, more fiddling. Worth it only if option 1's
   houses come out the wrong shape too often.
3. **No AI: vary the code-built houses in the builders** (roofs, porches, colours, trim from the same seeded pools).
   No GPU at all and done in a day, but they keep the flat code-built look next to the new AI buildings, so the
   street would look mixed.
4. **Do a test street first:** option 1 for 3 Maple Lane houses and 2 domes (about 1 hour of GPU), picks, then
   decide on the rest.

Recommendation: **4, then 1.** It's the cheapest way to see whether the grammar gives houses Hayden, Sofi and Grayson
like before spending three hours of GPU on them.
