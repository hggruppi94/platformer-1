# Everything you can see, and how each gets its new look (2 Dec 2026)

The full list is `everything_inventory.csv` (724 rows, one per visible thing; look-alike variants share a row). It
starts from `assets.csv` and adds everything built in code: buildings, rooms, NPCs, hats, clothes, hair, pickups,
effects, skies, UI and icons. Already done (69 rows marked `keep`: Nina, the 8 friends, the Tuftlings, Tuskwinter, the
42 props from PR #275, Rolo, the water) and the map thread's ground, landforms and grass (13 rows) are in the CSV but
**left out of everything below**. Left out of the CSV completely: audio, the ice cream cone (not used) and the 12 old
bodies the AI models replaced.

## What's left: 642 rows (760 models/pictures, since some rows hold several, e.g. 20 lost watches or 21 menu icons)

| Group | Rows | | Group | Rows |
| --- | --- | --- | --- | --- |
| Buildings & insides | 145 | | Pickups & items | 30 |
| Clothes & hats | 80 | | Bosses | 27 |
| Props | 76 | | UI & HUD | 27 |
| NPCs & townsfolk | 41 | | Vehicles & rides | 21 |
| Plants & trees | 39 | | Rocks & terrain bits | 18 |
| Ground & surfaces (tiling patches, boss skins) | 33 | | Decals/signs/posters | 15 |
| Effects & particles | 32 | | Enemies | 11 |
| Crowd & little aliens | 10 | | Animals & critters | 10 |
| Gadgets & weapons | 9 | | Skies & clouds | 8 |
| Friends & characters (hero bodies, centipede, Flurry, Otto) | 6 | | Icons (4 sets, 37 icons) | 4 |

## By method, with GPU time

| Method | Rows | Items | GPU hours |
| --- | --- | --- | --- |
| AI image-to-3D (0.11 h) | 314 | 399 | 43.9 |
| Character recipe (0.75 h) | 47 | 47 (43 paid; crowds ride on body remakes) | 32.3 |
| Design picks first (pictures, Hayden picks, then 3D; 0.75 h, machines 0.15 h) | 36 | 35 (Seraph parts, centipede boss and Thornknot's knots ride on their main design) | 20.6 |
| Texture-only repaint (0.07 h) | 71 | 72 | 5.0 |
| 2D redraw, Qwen image (0.02 h) | 32 | 65 | 1.3 |
| Shader/effect restyle | 125 | 125 | 0 (dev time instead) |
| Awaiting design picks (AI test models exist: 9 bosses + crown, 7 little aliens) | 17 | 17 | 0 now |
| **Total** | **642** | **760** | **about 103 GPU hours** |

Notes on the numbers:
- Shader/effect restyle is 125 rows of developer work (skies, effects, UI drawn in code, walk-in buildings and the
  code-built level pieces whose shapes the gameplay needs). Allow roughly half an hour to an hour each.
- If Hayden turns down an awaiting pick, that boss or alien moves to design picks first (+0.75 h each).
- The 9 old body kits (bunny, cat, dino, cow, hippo, kid, moth, dog, Earth kid) are still in game: every episode
  visitor, Far Future folk, Sunfolk/Moonfolk, Flurry and Isla are built on them. Remake those and the crowds follow.
- Hairstyles (20) and hats (26) must fit the hero heads, so do them after the two hero bodies.
- Things marked "Check" in the CSV notes (swamp water, waterfalls, the underwater view) may or may not be covered by
  the water pass; nothing was run to confirm.

## Proposed batch order (12-15 items a batch)

Most-seen first:
1. **Void town props:** basketball hoop, lab kit and shed, lantern post, old slide, picnic basket, sign post, soccer
   goal, tennis net, workbench, mothership pad, pool lip, spring cave and rim, tree house (15).
2. **Void town buildings and sky:** dome shell, Town Hall, Observatory, Potion Shop, Nina's and Dash's houses, haunted
   house, gate, portal ring, welcome sign, Void trees and flowers, clouds, ringed planet (15).
3. **Stars Hollow props:** gazebo, covered bridge, footbridge, dock, porch and roof, mailbox, mum planter, fence post,
   sandbox, slide tower, swing set, jack-o-lantern, fire truck, rowing boat (15).
4. **Stars Hollow buildings:** diner, bookshop, market, inn, homes, Maple Lane houses, fire station, hardware, school,
   the old oak, autumn trees, Halloween and festival bits (14).
5. **Tiling surface patches** (25, two batches): they dress every code-built wall in both towns, so they lift a lot
   for little GPU.
6. **UI and icons (2D):** title and loading pictures, both maps, intro cards, 37 icons, signs, posters, stickers,
   patterns, pixel effect sheets (one or two sessions; cheap).
7. **The player's kit:** 8 gadgets + sparkles, remnants, schematics, parcels, skateboard pickup (13); then the 14
   rides and upgrades (14).
8. **Characters, round 1:** the two hero bodies, then Earth's Nina, Bruno, Prue, Celeste and the busiest townsfolk
   (about 12). Round 2: the rest of Stars Hollow, Mr. Palmer (both), Astronaut, Green Man, Hermez, Granny Purl, Sir
   Squiggle, Seer, Wizard Lizard. Round 3: the 9 body kits and the episode visitors.
9. **Hats (26) and clothes pieces (20):** four batches of about 12, then the 20 hairstyles in two batches.
10. **Common enemies, design picks first:** Gloop, Glorp, Fizzler, Crocodillo, Time Goblin, shadow ghost, Peeper, Bog
    Wailer, Mucklings, cyber gorilla, Snappy, swamp giants (12 pictures for Hayden, then 3D).
11. **Void pickups:** the 20 lost watches, then sunken secrets and the 8 rare fish.

Then each portal world (one batch each, small ones paired): Secret Garden (22) · Swamps (17) · Rootmind + Shard Isle +
Dusk's Embrace · Frozen Moment + Lanternmoor + Dark Hollow · Rhythm Springs + Glenmoor (with Flurry, Fluffkins, Isla)
· Tide Reef + Far Future (with Otto) and the shared vein rocks · insides furniture.

Then lairs, races and quarters: Clockwork Tower (11) · Gloop Kingdom (9) · Boulder Canyon + Skyreach Trail (12) · Star
Arena (7) · race circuits and their obstacles, power-ups and life (about 15) · the quarters are mostly map thread and
shader work.

Last, bosses: Hayden's picks on the 10 waiting bosses and 7 little aliens first (no GPU), then design picks for the
11 bosses still to draw (the Agent of Chaos, the Seraph, the Hush, Thornknot, Captain Glitch, the Off-Beat, Mama
Glorp, Big Buzz, the Gloam, Ribbontail, the centipede's fight) and the mothership and mini saucers. Repaint the 8
boss skins only for a boss that keeps its shapes.
