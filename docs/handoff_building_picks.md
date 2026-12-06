# Handoff: Hayden's design picks (4 Dec 2026)

Where the "redo every asset with the AI pipeline" work stands, for whoever picks it up next.

## Hayden's picks
His full message (buildings, Void places, little aliens, bosses, minions, new characters) is in the project files at
`art/picks-2026-12-04.md`. More boss picks came later the same evening: Stormram 1 (animate the lightning),
Dawnsnatcher 3, Grumblefin 6, Crocodillo A, Boulderdillo 1 plus try 2 as a separate mini-boss, Grandfather Tock 1.

Standing rules from him:
- **No fall bits on buildings.** Pumpkins, hay bales and autumn leaves come off every design. The game will have
  4 seasons, so those become separate seasonal props later.
- **AI-made assets skip the baked-detail step** (bake_kit / char_detail, 3 Dec). Code-built flat-colour models still
  get baked. In assets.csv, mark baked detail as "n/a (AI-made)".
- **The bookshop's sign reads "Black, White & Read Bookstore".**
- **Characters are drawn in an A-pose** (5 Dec 2026: "the characters should always be A-posing, that way it is easier
  for the 3d animation"): every character try (bosses, minions, little aliens, new characters) stands front-on with arms
  out and down at about 45 degrees. The style block in pf1-ai-rebuild's tools/trellis_characters/README.md says so.
- **My Home keeps the vines from his original try 4** (not the thick vine of the first combine), and that vine is
  climbable.

## The order of the work (coordinator's plan)
1. **Stars Hollow and Void buildings:** combine the picked parts into one picture each, build each in 3D fitted to its
   building's box, and swap them in the game.
2. **New tries, 4 each:** a bigger library (from 4), a scarier haunted house, a scarier old gate, and the crack home.
   The Void's way home is a crack in the ground, not a ring; see the 2026-11-12 log entry for crack.gd.
3. **Unique town houses and Void domes.** The GitHub research is done (see below).
4. **Little aliens, then bosses, minions and new characters** (chaos minion 7 with no crown, wizard minion 6 with a
   wizard hat, an evil archer, Gloam 3, Hush 2). New tries for the Seraph, the centipede (uncanny creepy),
   Glimmerwing (insect-like), Ribbontail (red) and Off-Beat.

**GPU: one job at a time,** taking turns with the other threads (the faction leaders thread had it last). Wait for the
coordinator's "go" before starting a GPU job.

## Done
- **The 17 combined pictures**, drawn and posted on the picture page as the "Building picks" card
  (https://claude.ai/artifact/UCJSSfod35agY2vCrLNHZR). Scratch folder:
  `%TEMP%\claude\815b5c4b4c34a7d3\1d96914b-beb8-4876-8eb3-8fd39e15e7ac\scratchpad\picks\`.
  - Good: Town Hall s2, Fire Station s1, Hardware s2, School s2, Maple Inn s1, Corner Market s1, Dance Studio s1,
    Covered Bridge s1, Void Town Hall s1, Observatory s2.
  - Kept as they were: Potion Shop try 1, Nina's house try 1.
- **Branch `claude/building-picks`** (worktree `C:\Users\hggru\Game_dev\pf1-buildings`, from main, 2 commits, **not
  pushed**):
  - The vine on My Home is climbable by anyone (`build_earth.gd` `_home_vine`, `VINE_X` -4.2 = the left corner seen
    from outside). The roof is solid to stand on, and `wall_crawl.gd` gained vine-only climbing for the group
    `vine_climb`. New `test_home_vine` passes; wall_crawl and earth (both runs) pass. **Once My Home's 3D model
    exists, move `VINE_X`/`VINE_W` to where its vine is.**
  - `scripts/building_models.gd`, the runtime swap (called from `world_detail.gd`). For each building with a model at
    `res://models/buildings/<stars_hollow|void_town>/<snake_name>.glb`, it does three things:
    - takes the old outside out of drawing (meta `detail_prop_old`);
    - gives a walk-in building's CSG shell an invisible outside, keeping its collision and room;
    - adds the model.
  - `tools/fit_building.py` (Blender):
    - `box`: makes the box a model is fitted into, using prop_remesh.
    - `door`: cuts the doorway through a walk-in building's model.
  - `tools/dump_buildings.gd` writes `models/buildings/boxes.json`.
  - `tools/test_building_models.gd` passed with placeholder boxes, which were then deleted.
- **GitHub research for unique houses:** see `scratchpad/github_notes.md`.
  - The only open-source finds are durman/buildingnodes and a few shape-grammar demos; everything else is paid
    add-ons.
  - Plan: a CGA-style grammar of part pools (roof, storeys, porch, siding, colours, windows, door, chimney, extras),
    seeded by each house's family name, which writes each house's design. Then picture, then 3D.

## Queued, ready to run on the next GPU turn (scratch `picks\`)
1. `run_new_tries.ps1` (about 20 min of Qwen) draws:
   - 4 tries each: the bigger library, the scarier haunted house, the scarier old gate, the crack home
     (`new_tries.json`);
   - 2 seeds each of the 7 redraws (`redo_jobs.json`): bakery (pumpkin left), toy shop (windows), diner (keep the cup,
     lose the mushrooms), bookshop (spelling), Blastoff house (vane onto the roof ridge), gazebo (red roof, lights from
     2), My Home (original try 4, pumpkin off).

   Pick the best of each and save it as `<id>_r_pick.png`, add a card to the page, then re-run `python build_jobs.py`.
2. `build_buildings.ps1`:
   - Qwen draws straight-on front, side and back views.
   - Pixal3D builds the model.
   - project_views paints it.
   - fit_building box, prop_remesh, then fit_building door.
   - The models go straight into the branch. The covered bridge and gazebo replace their prop glbs.
   - `build_jobs.json` has 11 ready now; the redraws join after the picks.

## After the models are made
- **Check each model in game.** It should face front (+Z); the walls must not poke into a walk-in room; the doorway
  should line up. Tune `REACH`/`EXTRA_UP` in fit_building.py if needed.
- **Still to do in the game:**
  - Rename the bookshop's in-game sign (build_earth.gd `"Turn the Page Books"`).
  - The Dance Studio (a CSG barn, so `box_of` doesn't handle it yet).
  - The Library (walk-in, after the new tries).
- **Before merging:** compress_textures, the full test suite against main, assets.csv rows, a log entry in
  `docs/log/2026-12_01-07.md` plus INDEX.md, then push, a PR, and auto-merge.

## Housekeeping
- Hayden's save was backed up before every Godot run (`save.backup_vine_*.json`). Tests run through quiet_run.py.
- `claude/ai-rebuild` (worktree `pf1-ai-rebuild`) is the test branch with the AI pipeline tools (tools/trellis_stages)
  and the Kaggle overflow (commit 6c2338ae). Its uncommitted prop glbs are not this work's: leave them.

## Hayden's picks from the redraws and new tries (5 Dec 2026)
Saved in `previews/building_picks/picked/` (and as `<id>_r_pick.png` in the scratch `picks\` folder for build_jobs.py):
- Bakery = e_bakery_r_s2, Toy Shop = e_toy_shop_r_s2, Diner = e_diner_r_s2, Bookshop = e_bookshop_r_s6,
  Blastoff house = e_blastoff_house_r_s2, Gazebo = e_gazebo_r_s2, My Home = e_my_home_r_s1.
- Library = e_library_big_try4 **with the steeple from try 2** (needs one combined redraw, shown before 3D).
- Void haunted house = haunted_house2_try1, **with its mist animated in the game** (moving fog, not baked in).
- Void old gate = old_gate2_try1. Portal to Earth = crack_home2_try4 (the crack in the ground).
- Once My Home's model exists, line `VINE_X`/`VINE_W` in build_earth.gd up with its vine.

Side and back views now come from `tools/qwen_angle.py` (Qwen plus the multiple-angles LoRA): a square-on front from
the pick at angle 0.6, then the right side and back from that front. Plain Qwen kept drawing the front again.

## Where it stands (5 Dec 2026, afternoon)
- **In the game (commit 8ed49973):** Earth Town Hall, Dance Studio, Covered Bridge, Void Town Hall, Observatory,
  Potion Shop, Nina's house. They swap in at load (scripts/building_models.gd; WorldDetail.building_models).
- **Held back:** Fire Station, Hardware Store, Corner Market, School, Maple Inn, in source_art/buildings_needs_work/.
  Their models are much narrower than the room walls at wall height, so the wallpaper shows from the street. Growing
  them in fit_building.py made the roofs and bases huge (tried and taken out). Options for Hayden: 1) regenerate with
  the picture filling the footprint and no base, 2) shrink the room shells to the model, 3) fit by the walls and
  accept a wider roof.
- **Update (5 Dec, evening):** the Fire Station and Corner Market are in the game, refitted by their walls with
  `tools/refit_walls.py` (they were turned a few degrees and off-centre; their sources stay in buildings_needs_work/,
  which the refit reads). The Hardware Store, School and Maple Inn can't be refitted (see-through gaps low down and at
  the back; the School's is skewed): new models or smaller rooms, Hayden to pick. My Home's VINE_X/VINE_W still waits
  for its model.
- **Dance Studio:** refitted inside its flat footprint (REACH_OF in fit_building.py); test_earth's built-on check
  now uses the turned footprint.
- **Library:** the combo (try 4 with try 2's steeple) is in previews/building_picks/e_library_combo_try1..3.png and
  _sheet.png. Waiting for Hayden's pick (1 recommended). Not built in 3D yet.
- **The 7 redraws** (bakery, toy shop, diner, bookshop, Blastoff House, My Home, gazebo): front/side/back views are
  done in C:\Users\hggru\Game_dev\pf1-ai-rebuild\previews\rebuild_all\trellis\b3d_<id>\ (the gazebo front was redone
  at seed 3; the speckled one is front_speckled.png). Pixal3D trellis.glb is built for e_bakery, e_toy_shop, e_diner,
  e_bookshop and e_blastoff_house. Not yet built: e_my_home (stopped mid-build at the thread handoff) and e_gazebo.
  None is painted, fitted or swapped yet; nothing of theirs is in models/. Next: run the scratch build_b.ps1 (or its
  steps: trellis.py pixal3d-multi, project_views.py 180 60000 2048, then fit_building.py box + prop_remesh +
  fit_building.py door for buildings; prop_remesh to the old prop for the gazebo).
- **Tests (full suite, 177, branch vs main at bbd287e4):** 11 failed on the branch:
  - also fail on main (Hayden's settings and save): dash_goodbye, mind_voice, party, plant_clearance,
    playtest_nov14b, pond_friends
  - fixed on the branch: earth (Dance Studio, see above), detail_props (passes on the branch, fails on main)
  - flaky, passed on a re-run: episodes, swamps
  - skate_park: fails only with the branch checkout's old test profile; passes with `--profile fresh`. Not from
    this work (it fails with the building models turned off too).
  So no new failures.
- **GPU:** lock released, ComfyUI stopped, no job of this thread running.- **Still to do:** finish the 7 in 3D, check the shop ones for wallpaper poke-through, before/after shots
  (capture_building_models.gd, plus redo dance_studio and add the bridge), compress_textures + import, tests,
  commit and push. Then the haunted house (animate the mist), old gate and crack; My Home's VINE_X/VINE_W; the
  bookshop sign in build_earth.gd; log entry and assets.csv rows before merging. Don't merge yet.

## Added to the task list (Hayden, 5 Dec 2026, evening). Not started.
- **The castle school (Bojnice, the Void) inside and out** with the new graphic look: "redo the school inside with
  the new graphical updates", "and the outside tbh", "bojnice castle". Inside is tools/build_school.gd (3 floors,
  atrium, Entrance Garden), outside tools/build_town.gd (real-size footprint, too big for one AI model: it needs a
  plan of its own). The outside is to be based on the real Bojnice Castle; its layout already comes from
  OpenStreetMap through tools/fetch_bojnice.py. The inside keeps Sofi's blueprint layout (the Void School Sensory
  Plan, source_art/reference/world/school - *.jpg): Hayden, "the inside still has to look like sofis blueprint".
  New look only, same rooms.
- **Old Oak Elementary's inside** (Stars Hollow's school room, scripts/insides.gd) with the new look, after its new
  outside model (being rebuilt now, without a base).
- Both are rows in docs/art/everything_inventory.csv.
## Where it stands (5 Dec 2026, night)
- In the game: the Library, School and Hardware Store (rooms shrunk to fit, Hayden's pick 1) and the Maple Inn. See
  the log entry. The Hardware Store is the original pick's model (the no-base redraw came out a doorless tower).
- Waiting for Hayden: My Home, Bakery, Blastoff House (new models far smaller than their rooms: shrink their rooms
  too, keep as they are, or shrink only the shops) and the gazebo (new 3D worse than the current one, held back).
  Their models are in pf1-ai-rebuild\previews\rebuild_all\trellis\b3d_<id>\ (fitted.glb).
- Haunted house and old gate: 3D built (b3d_v_haunted_house, b3d_v_old_gate), being painted. The haunted house's
  mist is to be animated in the game, not baked in. The Portal to Earth (the crack) is still to draw and build.

## Paused (5 Dec 2026, 22:25, Hayden's GPU for Resonant)

- Nothing of this thread is running and gpu.lock is free. Every finished file is kept.
- Old gate: the new model is swapped in the worktree (models/props/dusks_embrace) but not committed yet: test it first.
- My Home, Bakery, Blastoff House: the street-view search shrank their rooms to cupboard size (3 to 5 m). These models
  have open porches and awnings all round. refit_walls.py now has INNER=1 (with shrink): it sizes the room from the
  model's cross-sections. The Bakery's cross-sections are about 7.4 x 8.7 m, but the room still comes out 3 x 3.6,
  so the rectangle search or the section outlines are still wrong (INNER_DEBUG=1 prints them). Don't use TALL for
  these three: the chimney smoke and the weathervane made the painted picture look taller than the house is.
- Still to do: rooms + insides + routines for the three, My Home's vine, tests, then the haunted house (the painted
  model has green smoke baked in), Portal to Earth (GPU), compress, full suite, picture page, merge #293.

## 6 Dec 2026

- Done: Bakery and Blastoff House (smaller rooms), Haunted House with moving mist, old gate.
- **To do later: My Home's new model.** The one made only holds a 3 x 2.5 m room (Hayden: "My Home keeps its old
  building for now and gets a new model later"). Remake it with walls going straight down and no big overhang, then
  fit it; My Home's vine (build_earth.gd VINE_X / VINE_W) gets lined up with it then.
- Portal to Earth: a mossy rim round the Void's crack (crack.gd stays how it works). Waiting for the GPU.
