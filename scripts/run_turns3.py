# Front/right/back/left views of Hayden's bug picks (4 Dec: "Flicker 8 and make a set B 3 too", "Moonwatch moth kid
# set B 2 and A 2"), each started from its own picked picture, the same way as the leaders' turnarounds.
import subprocess, sys, time
from pathlib import Path
T = Path(r"C:\Users\hggru\Game_dev\ai3d_out\faction_tries"); A = Path(r"C:\Users\hggru\Game_dev\ai3d_out")
QE = Path(r"C:\Users\hggru\Game_dev\Platformer 1\tools\trellis_stages\qwen_edit.py")
DESC = ("Same smooth cute 3D animated render style, soft lighting, crisp clean colours, look and size in the frame as image 1, "
        "full body, plain light grey background.")
BUG = "It stays a bug creature: a bug's head and face, no human face, no human skin."
PICKS = {
 "flicker_a8": ("the firefly bug creature", T / "flicker_v2" / "try_8.png", A / "faction_leaders", "Keep the cloak, the glowing tail-light, the wings, the storybook and the paper lantern."),
 "flicker_b3": ("the firefly bug creature", T / "flicker_bug" / "try_3.png", A / "faction_leaders", "Keep the hooded cloak, the glowing tail-light, the lace wings, the storybook and the paper lantern."),
 "moth_b2": ("the fuzzy moth bug creature", T / "kids_moonwatch_moth" / "try_2.png", A / "faction_kids", "Keep the moth wings, the feathery antennae, the tunic and the crescent-moon pin."),
 "moth_a2": ("the fuzzy moth bug creature", T / "moonwatch_moth_v2" / "try_2.png", A / "faction_kids", "Keep the moth wings, the feathery antennae, the tunic and the crescent-moon pin."),
}
jobs = []
for name, (c, pick, root, keep) in PICKS.items():
    d = root / name; front = d / "front.png"
    jobs.append((front, f"Redraw the same {c} from image 1 standing straight on in a relaxed A-pose, arms held a little away from the body, facing the camera, symmetrical, front view. Exactly the same character, colours and details. {keep} {BUG} {DESC}", pick))
    jobs.append((d / "right.png", f"Show the {c} from image 1 seen exactly from its right side, in profile, facing left, its whole body visible. {BUG} {DESC}", front))
    jobs.append((d / "back.png", f"Show the {c} from image 1 seen exactly from behind, its back towards us, no face visible. {DESC}", front))
    jobs.append((d / "left.png", f"Show the {c} from image 1 seen exactly from its left side, in profile, facing right, its whole body visible. {BUG} {DESC}", front))
with open(T / "prompts_turns3.txt", "w", encoding="utf-8") as pf:
    for o, ins, im in jobs: pf.write(f"{o} seed 1 from {im}: {ins}\n")
t0 = time.time(); fails = []
for o, ins, im in jobs:
    if o.exists(): continue
    o.parent.mkdir(parents=True, exist_ok=True); t = time.time()
    r = subprocess.run([sys.executable, str(QE), str(o), ins, str(im), "--seed", "1"], capture_output=True, text=True, cwd=QE.parent)
    if not o.exists(): fails.append(str(o))
    print(f"{'OK' if o.exists() else 'FAIL'} {o.parent.name}/{o.name} {time.time()-t:.0f}s" + ("" if o.exists() else " " + (r.stdout + r.stderr)[-400:]), flush=True)
print(f"failed {len(fails)} {fails}, {time.time()-t0:.0f}s")
