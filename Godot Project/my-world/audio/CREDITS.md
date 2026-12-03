# Audio credits

Every sound in the game is ours to ship: made in code for this game, or recorded/made by Hayden. Nothing is taken from
the show, from other games, or from sample packs. If you add a sound from somewhere else, it must be CC0 (public
domain), and it gets a line here with where it came from.

## Music (`audio/music/*.ogg`)

Most are written as data and synthesized from scratch by `tools/make_soundscape.py` (numpy + ffmpeg). Change a number in its
`SONGS` table and run it again; the same seed always makes the same track.

| Track | Where it plays | Made by |
|---|---|---|
| `earth_day.ogg` | Stars Hollow from 6:30 AM to 7:30 PM | `tools/make_soundscape.py` |
| `earth_night.ogg` | Stars Hollow at night | `tools/make_soundscape.py` |
| `town_day.ogg` | the Void in daylight | ACE-Step 1.5, 3 Dec 2026 (see below) |
| `town_night.ogg` | the Void at night | ACE-Step 1.5, 3 Dec 2026 (see below) |
| `skate_park.ogg` | the Void's Skate Park and the Hollow Skate Yard | `tools/make_soundscape.py` |
| `race.ogg` | Any race | `tools/make_soundscape.py` |
| `gloop_king.ogg` | When the Gloop King's after you | `tools/make_soundscape.py` |
| `scary_world.ogg` | Dusk's Embrace (the old Scary World) | `tools/make_soundscape.py` |
| `festival.ogg` | The Autumn Festival on the green | `tools/make_soundscape.py` |
| `barn_dance.ogg` | Madame Celeste's barn dance studio | `tools/make_soundscape.py` |
| `placeholder/*.ogg` | Interiors, the school, behind the Slivers | `tools/make_placeholder_audio.py` |

The Void's day and night songs were picked by Hayden on 3 Dec 2026 ("I like both of the songs, can we use both")
from two songs generated for this game with ACE-Step 1.5 (MIT licence, outputs OK for commercial use), run on our own
computer. Each was trimmed before its fade-out, its last 2 s folded over its start so it loops seamlessly, and
volume-matched to the synth track it replaced (44.1 kHz stereo Ogg Vorbis). `tools/make_soundscape.py` skips these two
so a run can't write over them.

## Ambience (`audio/ambience/*.ogg`)

Also made by `tools/make_soundscape.py`: `birds`, `wind`, `water`, `mothership_hum`, `alien_chirps`, `market`.

## The voice in your mind (`audio/mind/*.ogg`)

Every line the voice in your mind says (scripts/divine_mind.gd), spoken by `tools/make_mind_voice.py` with Kokoro, a
free text-to-speech model (Apache 2.0: https://github.com/hexgrad/kokoro), run on our own computer, and layered with
ffmpeg. The recordings are ours to ship. `audio/mind/lines.txt` is the list they're made from
(`tools/dump_mind_lines.gd`).

## Made in the game's code (no files)

- The little feedback sounds (chime, pop, tick, whoosh, thud, sparkle, buzz): `scripts/juice.gd`.
- The talking blips and the Green Man's hum: `scripts/soundscape.gd`.
- The old oak's hum: `scripts/earth_town.gd`.

## Sound effects (`audio/sfx/*.wav`)

Made for this game by `tools/make_placeholder_audio.py` and earlier work in this repo, except the 7 below.

These 7 were picked by Hayden on 3 Dec 2026 from sounds generated for this game with Stable Audio 3 Small SFX
(Stability AI), run on our own computer, then volume-matched to the others (mono, 44.1 kHz). Stable Audio is under the
Stability AI Community License: free to use while yearly revenue is under $1M; above that an Enterprise licence is
needed. The prompts are in `C:\Users\hggru\Projects\sound-test\gen_sfx3.py` (on Hayden's PC, outside this repo).

| Sound | Made by |
|---|---|
| `land.wav` | Stable Audio 3 Small SFX, 3 Dec 2026 |
| `pickup.wav` | Stable Audio 3 Small SFX, 3 Dec 2026 |
| `door.wav` | Stable Audio 3 Small SFX, 3 Dec 2026 |
| `level_up.wav` | Stable Audio 3 Small SFX, 3 Dec 2026 |
| `splash.wav` | Stable Audio 3 Small SFX, 3 Dec 2026 |
| `step_grass.wav` | Stable Audio 3 Small SFX, 3 Dec 2026 |
| `ui_accept.wav` | Stable Audio 3 Small SFX, 3 Dec 2026 |
