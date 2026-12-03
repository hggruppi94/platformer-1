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
    # the rest of the round 1 styles (Dec 3 2026)
    "afro": "a round afro: full, soft, tightly curled hair in a big round shape all over the head, the ears just showing",
    "afro_puffs": ("afro puffs: two round fluffy puffs of tightly curled hair high on each side of the top of the head, "
                   "the hair between them pulled smooth, each puff tied with a small bright red hair tie"),
    "curly_top": "a curly top: short neat sides and a thick mop of tight springy curls on top of the head",
    "big_curls": ("big bouncy curls: a full head of large round springy curls on top and all round the head, down to "
                  "the bottom of the ears"),
    "twin_tails": ("twin tails: two bunches of hair tied high on each side of the head above the ears with small bright "
                   "red hair ties, each hanging down to the shoulders, and a short straight fringe"),
    "space_buns": ("space buns: two round buns of hair high on top of the head, one on the left and one on the right, "
                   "the rest of the hair pulled up smooth"),
    "long_straight": ("long straight hair parted in the middle, tucked behind the ears and falling smoothly down the "
                      "back past the shoulders"),
    "long_braid": ("smooth brown hair covering the whole top and sides of the head, combed straight back from the "
                   "forehead into one long thick braid that hangs down behind the head along the back, so from the "
                   "front only the smooth hair on the head shows, the braid tied at its end with a small bright red "
                   "hair tie"),
    "bob_bangs": "a rounded chin-length bob with straight bangs across the forehead, neat and smooth",
    "pixie": "a short pixie cut: short soft layers close to the head and a little side-swept fringe, the ears showing",
    "side_ponytail": ("a side ponytail: the hair pulled over to the left side of the head into a bouncy ponytail tied "
                      "above the left ear with a small bright red hair tie, hanging down to the shoulder"),
    "swoop_fringe": "a swoop fringe: short neat sides and a long soft fringe swept across the forehead to one side",
    "middle_part": "a middle part: short neat hair parted in the middle, falling softly to each side of the forehead",
    "messy_mop": "a messy mop: thick tousled shaggy hair all over, falling a little over the forehead and the tops of the ears",
    "quiff": "a quiff: short neat sides and a big rounded wave of hair swept up and back at the front",
    "faux_hawk": "a faux-hawk: short sides and a strip of chunky spiky hair standing up along the middle from front to back",
    "top_knot": ("a top knot: short neat sides and the longer hair on top tied into a small round knot on the crown with "
                 "a small bright red hair tie"),
    "buzz_cut": "a buzz cut: very short, even, close-cropped hair all over the head, the shape of the head showing",
}
KEEP = ("Keep everything else exactly the same: the same face, eyes, eyebrows, mouth, ears, head shape and size, skin, "
        "grey tee, camera, framing and plain white background. Only add the hair. Plain medium brown hair, one even "
        "colour, no other accessories.")
# the front shouldn't draw what the side and back won't (the pilot ponytail's front added long temple wisps)
# (naming the side and the back here turned Qwen's fronts into side views: say "facing the camera" instead)
ONLY = ("The head stays facing straight at the camera exactly as in image 1. No loose strands, wisps or locks hanging "
        "in front of the ears or onto the shoulders unless the hairstyle says so, and no hair on the face, cheeks, "
        "chin or jaw.")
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
        p = f"Give the bald child in image 1 {hair}, {STYLE}. {KEEP} {ONLY}"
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
