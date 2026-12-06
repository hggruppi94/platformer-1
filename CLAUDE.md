# The Void: Sofi's game

A Godot 4.7 3D platformer built by Hayden from Sofi's characters and drawings. The player makes their own hero in the
character creator (since Oct 23, 2026: before that the player was Nina, who is now a friend in town). They live on
**Earth**, in a small Stars Hollow style town (since Oct 28, 2026: before that they lived in the Void and visited
Earth). The crack by the old oak leads to **the Void**, the alien town. Since Nov 14, 2026 nothing waits on the clock:
once the oak's awake the crack is open any time, jumping in makes it the Shift (Earth's midnight, the Void's dawn),
the Void's day loops round for as long as they stay, and going home lands them on Earth the next morning. Only The
First Night keeps the old shape (its fall at midnight, the pull home at the Void's dawn).

Read this first in every session so each iteration builds on the last one and doesn't start over.

## Where things are

- `Godot Project/my-world/`: the Godot project (`project.godot`)
  - `tools/build_*.gd`: **builders**. They generate the scenes, so never hand-edit a built `.tscn`. Change the
    builder and re-run it.
    - `build_town.gd` → `scenes/town/town.tscn`, plus the terrain, castle and garden `.res` files. The Void: the
      lake, Market, homes, Bojnice castle school on its hill, Observatory, Secret Gardens, Cloud Nest, mountains,
      green sky with cream cloud streaks, mothership.
    - `build_school.gd` → `scenes/school/school.tscn`, the castle school interior from Sofi's floor plans
      (`source_art/reference/world/school - *.jpg`). It has 3 floors, the atrium, the Entrance Garden with its
      greenhouse and vegetable beds, and the 3rd-floor window that looks out on the town's real mountains.
    - `build_earth.gd` → `scenes/earth/earth.tscn`, the Earth town (Stars Hollow style), where every game starts
      (`Game.START_SCENE`; the main scene is the title screen, `scenes/title/title.tscn`): the
      player's house with their bed (`My Home`, new games start at `HomeSpawn`), the town green and gazebo, shops,
      the barn dance studio, the portal to the Void by the old oak, and the sky's clouds, stars and moon.
    - `build_interiors.gd` (domed rooms: cafe, aquarium, restaurant, Nina's house), `build_scary_world.gd`, and
      `build_centipede/crocodillo/gloop/mothership.gd` for creatures and vehicles.
    - `theme.gd`: the shared look. `THEME = "alien"` maps every colour into the alien palette (oranges → teal,
      reds → magenta, greens → acid lime, whites → lavender). Builders call `tint()` / `light()` / `backdrop()`.
  - `scripts/`: game logic. Autoloads include `Clock` (`clock.gd`: Earth's clock, which always runs, the Void's,
    which only runs in the Shift, and the Shift), `Game`, `Dialogue` and `Quests`. `day_night.gd` handles the Void's sky and lamps, and `earth_world.gd`
    handles Earth's full day and night.
  - `dialogue/*.json`, `quests/*.json`, `routines/`, `shop/`: content, each with its own README.
  - `tools/test_*.gd`: tests. `tools/capture_*.gd`: screenshot tools.
  - `STATE_MACHINES.md`: where every "what's happening now" state lives, and the rule for shared ones (the
    player's controls are named holds: `Game.hold_controls("who", on)`, never `input_locked = true/false`; the mouse cursor likewise:
    `Game.hold_mouse("who", on)`, never `Input.mouse_mode = ...`).
- `source_art/`: Blender characters and Sofi's reference pictures (characters, enemies, world, floor plans). These
  are the source of truth for how things look.
- `previews/`: screenshots of recent work, one folder per feature.
- `assets.csv`: the asset catalog (28 Nov 2026), one row per asset with five tags: type, place, how it's made, baked
  detail, in game. Add a row when you add an asset, and update its row when you bake it or move it. It sits outside
  the Godot project on purpose (Godot would try to import a .csv inside it as translations).
- `models/props/` is sorted by place: one folder per place (`stars_hollow/`, `void_town/`, `rhythm_springs/`, `race/`,
  each portal world and boss lair...), plus `shared/` for props used in more than one place, `nature/`, `furniture/`,
  `surfaces/` and `bosses/` (tiling skins). Put a new prop in its place's folder, never loose in `models/props/`.
  A model's extracted textures (`<name>_<image>.png`) and `.import` files move with it.

## How to work

- **Godot:** `C:\Users\hggru\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
- **Build:** `godot --headless --path "Godot Project/my-world" --script res://tools/build_<x>.gd`
  - Rebuilding re-rolls every node's `unique_id`. If a builder's output didn't really change (for example the
    town, after a refactor), revert that `.tscn` instead of committing thousands of ID-only lines.
- **Test:** `godot --headless --path "Godot Project/my-world" --script res://tools/test_<x>.gd`
  - Usual set: layout, map, doors, walk_through, earth, dialogue, plus whatever the change touches (routines,
    quests, town_quests, shop, crocodillo, mothership, scary_world, clock, quick_fixes, player_menu).
  - **Run tests and builds through `tools/quiet_run.py`** so only failures, errors and the result line come back
    (the full output is kept in `tools/.quiet_logs/<test>.log`; read it if the short version isn't enough):
    `python tools/quiet_run.py -- <godot> --headless --path "Godot Project/my-world" --script res://tools/test_<x>.gd`
  - Searches skip built scenes, `.import` and `.uid` files (see `.ignore`): search the builder, not its `.tscn`.
  - Some tests have two runs: run the same test again with `-- --check-load` straight after, before running any
    other test.
  - A test that passes on one run and fails the next usually depends on Hayden's save (tests start from whatever
    time it holds). Find the cause rather than re-running it.
- **Previews:** run `python tools/quiet_run.py -- godot --path ... --script res://tools/capture_<x>.gd -- <folder>`.
  This needs a window, so no `--headless`. The shots are in the test profile folder it prints. Look at them, then
  copy them into `previews/<feature>/`.
- **Hayden's save** (`%APPDATA%\Godot\app_userdata\MyWorld\save.json`) and settings must never be lost. Since
  2 Dec 2026 every test, capture, playthrough, survey or profile run goes through `tools/quiet_run.py`, which gives
  it its own test profile (`.godot_test_profile/main/`, git-ignored: Godot's APPDATA / XDG_DATA_HOME moved there, so
  user:// and the screenshots live there). `scripts/save_guard.gd` stops any of those tools started without it.
  Builders, make_/dump_ tools and playtest_report still see the real folder. Tools still put the save aside and back
  as before (harmless in the profile).
- **Git:** commit and push straight to `main`. LFS handles png/jpg/blend/glb. Write commit messages in plain
  language for a kid's game. Don't commit the editor's `project.godot` section shuffle or stray `.uid` files from
  other work.
- Comments in code are full sentences that explain *why*, matching the surrounding style.

## GodotPrompter

This is a Godot project with GodotPrompter skills available. Before implementing any game system, you MUST check for a matching `godot-prompter:*` skill and invoke it. This applies to all agents, subagents, and sessions working in this repository.

Key skills: `player-controller`, `state-machine`, `event-bus`, `scene-organization`, `component-system`, `resource-pattern`, `godot-ui`, `hud-system`, `ai-navigation`, `camera-system`, `audio-system`, `save-load`, `inventory-system`, `godot-testing`.

For the full skill list, invoke `godot-prompter:using-godot-prompter`.

- The skills are installed on Hayden's PC only (user scope, with the `router`, `godot` and `disciplines` bundles
  from awesome-gamedev-agent-skills). Cloud sessions that don't have them carry on as usual.
- The skills give general Godot advice. Where they disagree with this file (builders, tests, save safety, style),
  this file wins.

## Names and story

- The town and world is **the Void** (or just "Void"). It was called "Galactopia" until Oct 2026 and "Galaxity" until
  Nov 8, 2026 (Hayden renamed it); don't bring either name back in anything the player sees. Code ids, node names and
  file names still say `galaxity` (e.g. `PortalToGalaxity`, the title screen's `"galaxity"` beat, capture file names):
  they are internal and safe to leave.
- Mr. Palmer is the mayor (on Earth he's just plain old Mr. Palmer). Rex is the skating husky who wants to be mayor,
  and Dash is his twin. The other characters are Bramble (the plant girl, with Snappy the flytrap), Heather (the
  horned cattle girl: Hayden named her Nov 8, 2026; she was "Clover" before that and "Bramble" until Nov 7, and her
  code id is still `clover`), Melody, Pip (they/them: Hayden, "sort of androgynous"), Rook (says woof), Ivy and Theo
  (Earth), Madame Celeste (Earth dance studio) and the lonely centipede (she/her; her school corner, Dark Hollow, and her home
  by the hollow log behind the old Scary World gate, one place at a time).
- The world behind the old gate in the Void's northwest woods (the centipede's home) is called **Dusk's Embrace** in
  everything the player sees (Hayden named it Nov 13, 2026; it was "the Scary World" before). Dark Hollow is a
  different place and keeps its name. Internal names still say scary_world (`scenes/scary_world/`,
  `scripts/scary_world.gd`, the "Scary World Gate" and "FromScaryWorld" nodes, `scary_world_*` flags and
  `scary_world.ogg`): leave them, saves and tests depend on them.
- In the show, kids are people on Earth and creatures in the Void. Since Oct 31, 2026 Nina is human on Earth (`nina_earth`;
  since Nov 7 from Hayden's picture: red-orange bob with a fringe, red bow, freckles, gap teeth, pink pinafore, yellow backpack) and stays her alien self in the Void. Since Nov 1, 2026 Bruno is too (`bruno` on
  Earth, `bruno_alien` in the Void, from Sofi's drawing). Prue's Earth look is still a placeholder.
- The player's hero is whoever the player makes; dialogue never assumes their name or gender (use `{player}`, `{they}`).

## Log (moved to docs/log/)

The full work log (285 entries, Oct to Dec 2026) lives in `docs/log/`, split by week, word for word, so it is no
longer loaded into every session. It is still the memory of every decision Hayden made, so use it:

- **Search the log first.** Before you change, explain or look for a system, place, character or script, Grep
  `docs/log/` for its name (or a word from the request) and read the matching entries. They name the exact files
  and functions, and hold Hayden's choices, what was tried, and what not to bring back. It is quicker than
  hunting through the code, and it is how you know what was already decided.
- **When you finish work, log it** at the top of the newest file in `docs/log/` (start a new `YYYY-MM_DD-DD.md`
  file for a new week, same weeks as the others), and add a one-line entry at the top of `docs/log/INDEX.md`.
  Same style as before: date, a bold one-line summary, Hayden's words, then short sub-points.
- Don't add log entries to this file. Keep this file short: it is read in full at the start of every session.

Most recent work (see INDEX.md for the rest):

- 2026-12-05: The faction leaders and their kids stand by their booths at the Recruiting Fair [2026-12_01-07.md; faction_fair.gd]
- 2026-12-04: The hero factions recruit at the castle school (try-outs, join/switch/solo, crest pin, first quests, Leaderboard, parade for the top faction) [2026-12_01-07.md; factions.gd, faction_fair.gd]
- 2026-12-03: The hero is one body, hero_base, slid from girl to boy, with a new face and 20 model hairstyles; a baked-detail test on it [2026-12_01-07.md; hero.gd, creator.gd, clothes.gd, export_hero_base.py, bake_hero_base_detail.py]
- 2026-12-02: The Void stands in a bowl of real landforms: the land past its walls rises into each quarter's country, rock towers stand inside, and huge islands... [2026-12_01-07.md; void_land.gd, world_detail.gd, quarter_land.gd, land_whimsy.gd]
- 2026-12-02: The ground gets real surfaces, and each quarter its own land: frosty highlands, terraces, mesas and a bog, with floating islands [2026-12_01-07.md; build_prop_surfaces.py, ground_surface.gd, ground_surfaces.gd, compress_textures.py]
- 2026-12-02: The Noon Quarter blazes: walking up the Sunway the sky bleaches gold-white and the sun climbs straight overhead [2026-12_01-07.md; day_night.gd, capture_quarter_gif.gd, quarter_level.gd]
- 2026-12-01: The pause menu is big picture tiles now, over the game blurred, and every button springs [2026-12_01-07.md; ui_juice.gd, pause_menu.gd, menu_backdrop.gd, capture_menus.gd]
- 2026-12-01: The corner minimap turns with the camera, so the way you're looking is always up [2026-12_01-07.md; map_screen.gd, capture_minimap_turn.gd]
- 2026-12-01: Dawn, Noon and Dusk are seamless too: every quarter is walked into over its own pass [2026-12_01-07.md; quarter_stream.gd, quarter_level.gd, capture_quarter_pass.gd]

## Open ideas / next up

- Skating (Hayden, Oct 23): THPS-style, every character playable with their own ride and moves, on controller and
  keyboard. Steps 1 to 4 are in (see the log). Bruno rides his SK8 Deck and coaches the lesson (Nov 1). Gap bonuses and timed runs are in (Nov 1). Races have their own circuits (Nov 11). Later: more grindable spots round town (boardwalk edges, castle steps).
- Clothes (Hayden, Oct 23): more clothes later. Mr. Palmer's town self could wear his outfit too.
- The Undergardens' roots and the Old Taproot (Hayden, Dec 5): they'll be redone completely when they come up in
  the asset creation pipeline. Their baked bark still looks like stacked bricks (the bake check of 28 Nov; the raw
  before/after pictures are kept outside the repo in `C:\Users\hggru\Game_dev\bake_review_2026-11-28`).
- Add new requests here as they come in, and move them to the log when they're done.
