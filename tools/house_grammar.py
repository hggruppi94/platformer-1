# Every house its own (Hayden's pick, 6 Dec 2026: "4: Test street first"): a little shape grammar, in the spirit of
# Mueller's CGA (docs/art/town_variation_options.md), that writes each house's design from pools of parts, seeded by
# the family's name so a house always comes out the same. The design is words for the picture step (the shared style
# block and the grey canvas, as for every picked building), then picture -> views -> 3D like the rest.
#
#   python tools/house_grammar.py [name ...]        prints each house's design (JSON), all of them with no names
#
# Stars Hollow homes are cosy storybook New England cottages; the Void's homes are domes, in the alien palette
# (teal, magenta, acid lime, lavender: tools/theme.gd). Pools say only what the house is made of and its shape;
# nothing seasonal (no pumpkins, hay bales or autumn leaves: those are separate props, the game has four seasons).
import hashlib, json, random, sys

EARTH = {
    "roof": ["a steep gable roof", "a curved gambrel barn-style roof", "a hipped roof with a little flared skirt",
             "a crooked gable roof that leans a little to one side", "a gable roof with a round turret on one corner",
             "a saltbox roof, long at the back"],
    "storeys": ["one cosy storey with a dormer window in the roof", "one and a half storeys, tall and narrow",
                "two storeys, the top one slightly overhanging the bottom"],
    "porch": ["a small covered stoop with two turned posts", "a wraparound porch with railings",
              "a deep front porch with a swing seat", "no porch, just three round stone steps up to the door"],
    "siding": ["painted clapboard", "fish-scale shingles", "rounded fieldstone with timber above",
               "soft old brick", "board-and-batten planks"],
    "colours": [("sage green", "cream trim"), ("butter yellow", "white trim"), ("dusty blue", "white trim"),
                ("rose pink", "plum trim"), ("lilac", "cream trim"), ("mint", "chocolate brown trim"),
                ("terracotta", "cream trim"), ("pale teal", "mustard trim")],
    "windows": ["round porthole windows", "tall arched windows with little shutters", "diamond-pane leaded windows",
                "bay windows with window boxes of flowers", "small square windows with heart cut-out shutters"],
    "door": ["a round-topped wooden door", "a bright painted door with a brass knocker", "a Dutch half door",
             "a door with a little round window"],
    "chimney": ["a crooked stone chimney", "a tall twisted brick chimney", "two little chimneys",
                "a fat round chimney with a cap"],
    "extra": ["a copper weathervane shaped like a fish", "a little bird house on a post by the door",
              "a climbing rose up one wall", "a round attic window like an eye", "a tiny balcony under the gable",
              "a bell hanging by the door", "a lantern on a curly iron bracket", "a moon-shaped window in the gable"],
}

VOID = {
    "cap": ["a tall onion-shaped dome", "a wide squat dome like a mushroom cap", "a stack of two domes, a small one on top",
            "a dome with a twisted spiral tip", "a ribbed dome like a seashell", "a dome with a soft crooked lean"],
    "bands": ["one glowing band round its middle", "two thin rings of little lights", "a scalloped band at its foot",
              "a spiral stripe winding up it"],
    "windows": ["round porthole windows rimmed in brass", "tall teardrop windows", "star-shaped windows",
                "crescent-moon windows", "a ring of tiny round windows"],
    "door": ["a round door like a hatch", "a pointed arch door", "a door shaped like a keyhole",
             "a sliding oval door with a glowing edge"],
    "top": ["a little antenna with a glowing ball", "a crystal sprouting", "a tiny telescope",
            "a curly spire", "a small spinning star", "a sprout of glowing alien leaves"],
    "colours": [("teal", "lavender bands"), ("magenta", "acid lime bands"), ("lavender", "teal bands"),
                ("acid lime", "magenta bands"), ("deep violet", "teal bands"), ("pale lavender", "magenta bands")],
    "extra": ["a little porch of curved glass", "a round garden of glowing mushrooms by the door",
              "a ladder up the side to a hatch", "a lantern hanging on a hooked post", "a small side bubble room",
              "a curly mailbox on a stalk"],
}


def rng_for(name: str) -> random.Random:
    # The same name always gives the same house (Python's own hash() changes each run, so not that)
    return random.Random(int(hashlib.sha1(name.encode()).hexdigest()[:12], 16))


def pick(name: str, pools: dict, used: dict) -> dict:
    # One part from each pool, by the name's own luck, but never one a neighbour on the same street already has (the
    # next free one round the pool instead), so no two houses in a row share a colour, a roof or a chimney
    r = rng_for(name)
    p = {}
    for k, v in pools.items():
        i = r.randrange(len(v))
        taken = used.setdefault(k, set())
        for step in range(len(v)):
            if (i + step) % len(v) not in taken:
                i = (i + step) % len(v)
                break
        taken.add(i)
        p[k] = v[i]
    return p


def earth_house(name: str, used: dict) -> dict:
    p = pick(name, EARTH, used)
    wall, trim = p["colours"]
    words = (f"the {name} family's little town house: {p['storeys']}, with {p['roof']}, walls of {p['siding']} "
             f"in {wall} with {trim}, {p['windows']}, {p['door']}, {p['porch']}, {p['chimney']}, and "
             f"{p['extra']}. A cosy storybook New England cottage, standing on its own with its walls going straight "
             f"down to the ground, no base, no fence, no garden. No pumpkins, hay bales or autumn leaves.")
    return {"name": name, "world": "earth", "parts": p, "prompt": words}


def void_dome(name: str, used: dict) -> dict:
    p = pick(name, VOID, used)
    main, bands = p["colours"]
    words = (f"{name}, a little alien home in a magical town: {p['cap']} in {main} with {bands}, "
             f"{p['bands']}, {p['windows']}, {p['door']}, {p['top']} on top, and {p['extra']}. A round dome house "
             f"standing on its own, its walls going straight down to the ground, no base, no garden.")
    return {"name": name, "world": "void", "parts": p, "prompt": words}


# The test street (6 Dec 2026): three Maple Lane homes and two Void domes (Nina's already has its picked model)
TEST_STREET = [("Hollis", earth_house), ("Okafor", earth_house), ("Larkspur", earth_house),
               ("Dash's House", void_dome), ("Melanie's House", void_dome)]

if __name__ == "__main__":
    want = sys.argv[1:]
    used = {"earth": {}, "void": {}}
    out = []
    for n, f in TEST_STREET:                       # in street order, so each house's neighbours are settled first
        d = f(n, used["earth" if f is earth_house else "void"])
        if not want or n in want:
            out.append(d)
    print(json.dumps(out, indent=1))
