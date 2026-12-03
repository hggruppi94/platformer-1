# Hair pilot, step 1: Qwen-Image-Edit draws a hairstyle onto hero_base's own bald head (hb_bust.py's renders), words
# only for the style (never a character picture as the style anchor). The front first; then the side and the back, each
# from the bald view with the new front as the second picture, so all three are the same hairdo.
#   python hair_pictures.py <hair dir> <style id> [front|views] [seeds, comma separated]
import json, subprocess, sys
from pathlib import Path
H = Path(sys.argv[1]); SID = sys.argv[2]
STAGE = sys.argv[3] if len(sys.argv) > 3 else "front"
SEEDS = [int(s) for s in (sys.argv[4] if len(sys.argv) > 4 else "1,2").split(",")]
QE = Path(__file__).resolve().parent.parent / "qwen_edit.py"
STYLE = ("in a soft painted cute 3D animated film render style with a gentle mystical, whimsical fantasy feel, like a "
         "modern animated fairy-tale storybook movie: playful, slightly exaggerated storybook shapes, chunky rounded "
         "proportions, smooth satin-matte surfaces with fine detail, soft even studio lighting, crisp clean colours")
STYLES = {
    "ponytail": ("a high ponytail: smooth hair pulled back from the forehead and up into a thick, bouncy ponytail high on "
                 "the back of the head, tied with a small bright red hair tie, the ponytail curving down behind the "
                 "head to the neck, a couple of soft wisps at the temples, the ears showing"),
    "spikes": ("spiky hero hair: short chunky rounded spikes sweeping up and a little back, like a cartoon adventure "
               "hero, one small spike of fringe over the forehead, short and neat at the sides above the ears, the "
               "ears showing"),
}
KEEP = ("Keep everything else exactly the same: the same face, eyes, eyebrows, mouth, ears, head shape and size, skin, "
        "grey tee, camera, framing and plain white background. Only add the hair. Plain medium brown hair, one even "
        "colour, no other accessories.")
hair = STYLES[SID]
out = H / SID
out.mkdir(parents=True, exist_ok=True)
log = json.loads((out / "prompts.json").read_text()) if (out / "prompts.json").exists() else {}


def run(o, prompt, imgs, seed):
    r = subprocess.run([sys.executable, str(QE), str(o), prompt, *map(str, imgs), "--seed", str(seed)],
                       cwd=QE.parent, capture_output=True, text=True)
    print(o.name, (r.stdout.strip().splitlines() or [r.stderr[-300:]])[-1], flush=True)
    log[o.name] = {"prompt": prompt, "seed": seed, "images": [Path(i).name for i in imgs]}


if STAGE == "front":
    for sd in SEEDS:
        p = f"Give the bald child in image 1 {hair}, {STYLE}. {KEEP}"
        run(out / f"front_s{sd}.png", p, [H / "bald_front.png"], sd)
else:
    front = out / "front.png"                       # the picked front
    for view, words in (("side", "seen from the side exactly as image 1, facing left"),
                        ("back", "seen from behind exactly as image 1, the back of the head towards us")):
        for sd in SEEDS:
            p = (f"Give the bald child in image 1 exactly the same hairstyle as the child in image 2, {words}: {hair}, "
                 f"{STYLE}. {KEEP}")
            run(out / f"{view}_s{sd}.png", p, [H / f"bald_{view}.png", front], sd)
(out / "prompts.json").write_text(json.dumps(log, indent=1))
