class_name Hero
extends RefCounted

# The player's own character, made in the character creator (scripts/creator.gd) and kept in Game.hero:
#
#   name and pronouns   what everyone calls them ({player}, {they}... in dialogue: scripts/dialogue.gd)
#   body                the body they start from (BODIES: Sofi's hippo, cow, moth, alien and kid bodies, an Earth kid,
#                       a bunny, a cat and a dino, and the secret dog-kid once it's found)
#   looks               colours (fur, hair, eyes, an accent, blush, brows, their own top, bottoms and shoes), hairstyle
#                       (scripts/hairstyles.gd), extras on or off, height, head size and build
# Their outfit is Game.outfits["hero"] (scripts/clothes.gd), like everyone else's.

# Each body's face parts, for face sculpting (scripts/face_sculpt.gd): where each eye (the left one: the right is its
# mirror), the nose, the mouth and each ear sit on the model (in Godot's model space), how far round that spot its
# pieces reach ("r"), and which parts they're made of. A body without a feature (the alien has no ears) leaves it out,
# and its slider goes away. "head" is the middle of the head, which noses and ears grow out from. Ears can be a list:
# antennae or horns grow with them ("ears_name" says so on the slider).
const BODIES := {
	# The hero's one body since Dec 3 2026: hero_base, a human kid shaped by sliders (blend shapes) from girl to boy,
	# with its face parts and finished hairstyles as their own meshes on it (tools/export_hero_base.py). SHAPE, FACE and
	# MODEL_HAIR say what the creator can change; apply() sets it all.
	"hero_base": {"name": "Hero", "char": "hero_base", "model": "res://models/characters/hero_base.glb",
		"hair": [], "hair_base": true, "extras": [], "extras_name": "", "human": true, "sliders": true, "face": {}},
	# The creator's one body from Nov 7 to Dec 3 2026: a human kid, a girl or a boy (Hayden, 7 Nov 2026). Townsfolk and
	# Nina still wear them (scripts/townsfolk.gd); an old hero on one becomes hero_base (migrate()). Their own hair is a close cap that
	# stays on under every hairstyle ("hair_base"), so they're never bald under one (tools/build_hero_bodies.py).
	"human_girl": {"name": "Girl", "char": "human_girl", "model": "res://models/characters/human_girl.glb",
		"hair": ["Hair"], "hair_base": true, "extras": [], "extras_name": "", "human": true,
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.098, 1.09, 0.2), "r": 0.1},
			"nose": {"at": Vector3(0, 1.02, 0.23), "r": 0.05},
			"mouth": {"at": Vector3(0, 0.945, 0.2), "r": 0.07},
			"ears": {"at": Vector3(0.245, 1.09, -0.01), "r": 0.08, "parts": ["Skin", "Ear Inner"]}}},
	"human_boy": {"name": "Boy", "char": "human_boy", "model": "res://models/characters/human_boy.glb",
		"hair": ["Hair"], "hair_base": true, "extras": [], "extras_name": "", "human": true,
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.098, 1.09, 0.2), "r": 0.1},
			"nose": {"at": Vector3(0, 1.02, 0.23), "r": 0.05},
			"mouth": {"at": Vector3(0, 0.945, 0.2), "r": 0.07},
			"ears": {"at": Vector3(0.245, 1.09, -0.01), "r": 0.08, "parts": ["Skin", "Ear Inner"]}}},
	# The older bodies: the creator doesn't offer them any more, but townsfolk, racers and episode guests wear them
	"hippo": {"name": "Hippo", "char": "nina", "model": "res://models/characters/nina.glb",
		"hair": ["Hair"], "extras": ["Bow"], "extras_name": "Hair bow",
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.105, 1.18, 0.215), "r": 0.1},
			"nose": {"at": Vector3(0, 1.035, 0.22), "r": 0.13, "root": Vector3(0, 1.02, 0.13),
				"parts": ["Skin", "Nostril", "Mouth", "Tongue", "Teeth"]},
			"mouth": {"at": Vector3(0, 0.95, 0.255), "r": 0.1},
			"ears": {"at": Vector3(0.215, 1.335, -0.03), "r": 0.09, "parts": ["Skin", "Ear Inner"]}}},
	"kid": {"name": "Kid", "char": "dash", "model": "res://models/characters/bike_boy.glb",
		"hair": ["Hair"], "extras": ["Cap", "Cap White", "Glasses", "Lens Shine"], "extras_name": "Cap and shades",
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.1, 1.16, 0.22), "r": 0.075},
			"nose": {"at": Vector3(0, 1.025, 0.235), "r": 0.05},
			"mouth": {"at": Vector3(0.005, 0.97, 0.205), "r": 0.07},
			"ears": {"at": Vector3(0.255, 1.085, -0.015), "r": 0.08}}},
	"moth": {"name": "Moth", "char": "pip", "model": "res://models/characters/moth_kid.glb",
		"hair": ["Mane Orange", "Mane Teal", "Mane Purple", "Mane Pink"], "extras": ["Wing Pink", "Wing Yellow", "Wing Orange"],
		"extras_name": "Wings",
		"face": {"head": Vector3(0, 1.07, 0),
			"eyes": {"at": Vector3(0.105, 1.09, 0.205), "r": 0.1},
			"nose": {"at": Vector3(0, 1.02, 0.245), "r": 0.04},
			"mouth": {"at": Vector3(0, 0.96, 0.225), "r": 0.07},
			"ears": [{"at": Vector3(0.275, 1.055, -0.015), "r": 0.08, "parts": ["Skin", "Skin Shade"]},
				{"at": Vector3(0.15, 1.47, 0.05), "r": 0.16, "root": Vector3(0.075, 1.32, 0.045),
					"parts": ["Antenna", "Antenna Tip"]}], "ears_name": "Ears and antennae"}},
	"cow": {"name": "Cow", "char": "clover", "model": "res://models/characters/cattle_girl.glb",
		"hair": ["Hair", "Hair Shade", "Hair Tip Teal", "Hair Tip Lavender"], "extras": ["Alien Charm", "Star", "Glow Teal", "Glow Violet"],
		"extras_name": "Charm and glow",
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.105, 1.11, 0.195), "r": 0.1},
			"nose": {"at": Vector3(0, 1.01, 0.2), "r": 0.07, "root": Vector3(0, 1.01, 0.15),
				"parts": ["Muzzle", "Nose", "Mouth"]},
			"mouth": {"at": Vector3(0, 0.99, 0.22), "r": 0.04},
			"ears": [{"at": Vector3(0.262, 0.99, 0.03), "r": 0.08, "parts": ["Fur", "Fur Light"]},
				{"at": Vector3(0.265, 1.445, -0.005), "r": 0.15, "root": Vector3(0.16, 1.27, 0.0),
					"parts": ["Horn", "Horn Tip"]}], "ears_name": "Ears and horns"}},
	"alien": {"name": "Alien", "char": "green_man", "model": "res://models/characters/green_man.glb",
		"hair": [], "extras": [], "extras_name": "",
		"face": {"head": Vector3(0, 1.12, 0),
			"eyes": {"at": Vector3(0.09, 1.115, 0.15), "r": 0.1},
			"mouth": {"at": Vector3(0, 0.943, 0.085), "r": 0.03, "parts": ["Mouth"]}}},
	# Bodies made for the creator (tools/build_hero_bodies.py)
	"earth_kid": {"name": "Earth kid", "char": "earth_kid", "model": "res://models/characters/earth_kid.glb",
		"hair": ["Hair"], "extras": ["Backpack", "Backpack Dark"], "extras_name": "Backpack",
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.09, 1.1, 0.2), "r": 0.1},
			"nose": {"at": Vector3(0, 1.035, 0.23), "r": 0.05},
			"mouth": {"at": Vector3(0, 0.955, 0.195), "r": 0.07},
			"ears": {"at": Vector3(0.245, 1.09, -0.01), "r": 0.08, "parts": ["Skin", "Ear Inner"]}}},
	"bunny": {"name": "Bunny", "char": "bunny", "model": "res://models/characters/bunny.glb",
		"hair": [], "extras": ["Flower", "Flower Middle"], "extras_name": "Flower",
		"face": {"head": Vector3(0, 1.09, 0),
			"eyes": {"at": Vector3(0.09, 1.12, 0.21), "r": 0.1},
			"nose": {"at": Vector3(0, 1.02, 0.23), "r": 0.14, "root": Vector3(0, 1.02, 0.17),
				"parts": ["Nose", "Fur Light", "Whisker"]},
			"mouth": {"at": Vector3(0, 0.95, 0.2), "r": 0.06},
			"ears": {"at": Vector3(0.115, 1.47, -0.01), "r": 0.1, "root": Vector3(0.1, 1.31, 0.0),
				"parts": ["Ear", "Ear Lining"]}}},
	"cat": {"name": "Cat", "char": "cat", "model": "res://models/characters/cat.glb",
		"hair": [], "extras": ["Collar", "Bell"], "extras_name": "Bell collar",
		"face": {"head": Vector3(0, 1.09, 0),
			"eyes": {"at": Vector3(0.09, 1.11, 0.205), "r": 0.1},
			"nose": {"at": Vector3(0, 1.02, 0.22), "r": 0.14, "root": Vector3(0, 1.02, 0.16),
				"parts": ["Nose", "Fur Light", "Whisker"]},
			"mouth": {"at": Vector3(0, 0.955, 0.195), "r": 0.06},
			"ears": {"at": Vector3(0.15, 1.33, 0.0), "r": 0.08, "root": Vector3(0.12, 1.27, 0.0),
				"parts": ["Ear", "Ear Lining"]}}},
	"dino": {"name": "Dino", "char": "dino", "model": "res://models/characters/dino.glb",
		"hair": [], "extras": ["Scarf"], "extras_name": "Scarf",
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.095, 1.15, 0.205), "r": 0.1},
			"nose": {"at": Vector3(0, 1.01, 0.2), "r": 0.15, "root": Vector3(0, 1.02, 0.12),
				"parts": ["Skin", "Nostril", "Mouth", "Tongue", "Teeth"]},
			"mouth": {"at": Vector3(0, 0.96, 0.285), "r": 0.08},
			"ears": [{"at": Vector3(0.24, 1.1, -0.035), "r": 0.06},
				{"at": Vector3(0.09, 1.365, -0.04), "r": 0.08, "root": Vector3(0.08, 1.33, -0.03), "parts": ["Horn"]}],
			"ears_name": "Ears and horns"}},
	# Secret bodies: they don't walk on two legs, so they aren't in the creator's list until they're unlocked
	# (SECRETS)
	"dog": {"name": "Dog-kid", "char": "rook", "model": "res://models/characters/rook.glb",
		"hair": ["Hair"], "extras": ["Collar", "Stud", "Tag"], "extras_name": "Collar",
		"face": {"head": Vector3(0, 1.1, 0),
			"eyes": {"at": Vector3(0.085, 1.1, 0.21), "r": 0.075},
			"nose": {"at": Vector3(0, 1.03, 0.235), "r": 0.05},
			"mouth": {"at": Vector3(0, 0.96, 0.205), "r": 0.07},
			"ears": {"at": Vector3(0.255, 1.085, -0.015), "r": 0.08}}},
}
# The bodies the creator offers: just hero_base (girl or boy is its "girl" slider)
const BODY_ORDER := ["hero_base"]
const OLD_HUMANS := ["human_girl", "human_boy"]

# hero_base's sliders. SHAPE: the body's blend shapes (and "legs", a bone scale), each [low, high, default]. Every
# mesh on the model that has a blend shape of that name follows it (the face parts and the hair carry the body's keys
# too, so they stay on the face as it changes).
const SHAPE := {"girl": [0.0, 1.0, 0.0], "build": [-1.0, 1.0, 0.0], "cheeks": [-1.0, 1.0, 0.0],
	"jaw": [-1.0, 1.0, 0.0], "nose": [-1.0, 1.0, 0.0], "chin": [-1.0, 1.0, 0.0], "legs": [0.85, 1.2, 1.0]}
const SHAPE_NAMES := {"girl": "Girl-boy shape", "build": "Build", "cheeks": "Cheeks", "jaw": "Jaw", "nose": "Nose",
	"chin": "Chin", "legs": "Legs"}
# The face: sliders (blend shapes on the face parts) and picks (which face part meshes show)
const FACE_SLIDERS := {"eye_size": [-1.0, 1.0, 0.0], "eye_lids": [0.0, 1.0, 0.0], "eye_spacing": [-1.0, 1.0, 0.0],
	"smile": [-1.0, 1.0, 0.4], "brow_raise": [-1.0, 1.0, 0.0], "brow_thick": [-1.0, 1.0, 0.0],
	"lopsided": [-1.0, 1.0, 0.0]}
const FACE_NAMES := {"eye_size": "Eye size", "eye_lids": "Eyelids", "eye_spacing": "Eye spacing", "smile": "Smile",
	"brow_raise": "Brows up", "brow_thick": "Brow thickness", "lopsided": "Lopsided grin"}
const EYE_STYLES := {"plain": "Eyes Plain", "star": "Eyes Star", "shimmer": "Eyes Shimmer"}
const EYE_STYLE_NAMES := {"plain": "Round", "star": "Starry", "shimmer": "Shimmery"}
const MOUTHS := {"smile": ["Mouth Smile"], "grin": ["Mouth Grin", "Tongue"]}
const TEETH := {"none": [], "teeth": ["Teeth"], "gap": ["Teeth Gap"], "missing": ["Teeth Missing"]}
const TEETH_NAMES := {"none": "Hidden", "teeth": "Neat", "gap": "Gappy", "missing": "One missing"}
const LASHES := {"none": [], "short": ["Lashes"], "long": ["Lashes Long"]}
const MARKS := {"freckles": "Freckles", "crescent": "Crescent Mark", "plaster": "Plaster", "plaster_knee": "Plaster Knee",
	"glow_blush": "Glow Blush"}
const MARK_NAMES := {"freckles": "Freckles", "crescent": "Crescent mark", "plaster": "Plaster", "plaster_knee": "Knee plaster",
	"glow_blush": "Glowing cheeks"}
# Every face part mesh, so the ones not picked can be hidden (Brows and Blush always show)
const FACE_MESHES := ["Eyes Plain", "Eyes Star", "Eyes Shimmer", "Lashes", "Lashes Long", "Mouth Smile", "Mouth Grin",
	"Tongue", "Teeth", "Teeth Gap", "Teeth Missing", "Freckles", "Crescent Mark", "Plaster", "Plaster Knee", "Glow Blush"]
# The hairstyles built on the model (Hairstyles numbers to their mesh). A style without one here, or whose mesh isn't
# on the model yet, falls back to the code-built one (scripts/hair_kit.gd).
const MODEL_HAIR := {12: "Hair Ponytail", 13: "Hair Twin Tails", 14: "Hair Space Buns", 15: "Hair Long Straight",
	16: "Hair Long Braid", 17: "Hair Bob Bangs", 18: "Hair Pixie", 19: "Hair Big Curls", 20: "Hair Afro Puffs",
	21: "Hair Side Ponytail", 22: "Hair Spikes", 23: "Hair Swoop Fringe", 24: "Hair Middle Part", 25: "Hair Messy Mop",
	26: "Hair Quiff", 27: "Hair Faux Hawk", 28: "Hair Top Knot", 29: "Hair Curly Top", 30: "Hair Afro", 31: "Hair Buzz Cut"}
# hero_base's skin texture is painted in this colour (sRGB): a skin tone is the texture times tone / SKIN_PAINT
const SKIN_PAINT := Color8(172, 105, 72)
# Skin tones that look different on hero_base's painted skin than their swatch: the palest one read as almost white
# in bright light (the slider-limits check, Dec 3 2026), so it's a touch warmer on the skin
const SKIN_WARM := {1: Color(0.96, 0.8, 0.68)}
# The face sliders' limits together (the slider-limits check): eye_size scales each eye by up to EYE_GROW either way
# about its own centre and eye_spacing moves it EYE_STEP sideways, so with big eyes the spacing is held where the
# eye's inner edge stays off the nose and its outer edge on the face (in metres from the middle, at the eye's widest)
const EYE_GROW := 0.25
const EYE_STEP := 0.012
const EYE_MID := 0.0607
const EYE_HALF := 0.0272
const EYE_INNER := 0.022
const EYE_OUTER := 0.1
# How far the hips rise per unit of leg scale (the thigh to the floor in the rest pose, metres)
const LEG_LIFT := 0.358
# Footwear that's its own piece over the whole foot: hero_base's own shoes come off under it (scripts/clothes.gd)
const BOOTS := ["moon_boots"]
# Secret bodies, and how each one's found (kept by the save once found: Game.items "secret:<body>"). The creator has
# only the human kids now, so none are offered; the dog-kid's entry stays for saves that already found it.
const SECRETS := {
	"dog": {"flag": "skate_lesson_done", "hint": "Finish Coach Bruno's skate lesson"},
}
const SECRET_ORDER := []
# Older bodies that a hero made before the human kids becomes a girl from (the rest become a boy), unless their
# pronouns say otherwise (migrate())
const GIRLISH := ["hippo", "cow", "bunny", "moth", "cat"]
const PRONOUNS := {
	"they": {"they": "they", "them": "them", "their": "their", "theirs": "theirs", "themself": "themself", "are": "are"},
	"she": {"they": "she", "them": "her", "their": "her", "theirs": "hers", "themself": "herself", "are": "is"},
	"he": {"they": "he", "them": "him", "their": "his", "theirs": "his", "themself": "himself", "are": "is"},
}

# More colours for the creator than the wardrobe's few (scripts/clothes.gd PALETTE): colour 0 is the body's own
const SWATCHES := [
	Color(0.98, 0.85, 0.75), Color(0.93, 0.72, 0.58), Color(0.78, 0.55, 0.4), Color(0.55, 0.38, 0.27),
	Color(0.35, 0.24, 0.18), Color(0.15, 0.12, 0.14), Color(0.95, 0.95, 0.97), Color(0.6, 0.6, 0.68),
	Color(0.95, 0.3, 0.3), Color(1.0, 0.55, 0.25), Color(1.0, 0.85, 0.3), Color(0.55, 0.85, 0.35),
	Color(0.3, 0.75, 0.6), Color(0.35, 0.8, 0.95), Color(0.35, 0.5, 1.0), Color(0.6, 0.45, 1.0),
	Color(0.85, 0.5, 0.95), Color(1.0, 0.55, 0.75), Color(0.6, 0.55, 0.5), Color(0.75, 0.95, 0.85),
	# 21 on: more skin tones for the human kids
	Color(0.88, 0.68, 0.54), Color(0.68, 0.47, 0.33), Color(0.46, 0.31, 0.21), Color(0.29, 0.19, 0.13),
]
# The skin tones a human kid can have (numbers into SWATCHES, from 1), lightest to darkest
const SKIN_TONES := [1, 2, 21, 3, 22, 4, 23, 5, 24]
const COLOR_PARTS := ["fur", "hair", "eyes", "accent", "blush", "brows", "top", "bottoms", "shoes"]
const COLOR_NAMES := {"fur": "Fur / skin", "hair": "Hair", "eyes": "Eyes", "accent": "Accent", "blush": "Blush",
	"brows": "Brows", "top": "Top", "bottoms": "Bottoms", "shoes": "Shoes"}
# Which of each body's parts a colour goes on, beyond Clothes.OWN_LOOKS and Clothes.OWN_CLOTHES
const BROWS := ["Brow"]

const SIZES := {"height": [0.8, 1.2], "head": [0.8, 1.4], "build": [0.8, 1.3]}


static func blank(girl := true) -> Dictionary:
	# A fresh hero to start from: hero_base as a girl with a high ponytail (or a boy with hero spikes), brown hair,
	# named nothing yet
	return {"name": "", "pronouns": "she" if girl else "he", "body": "hero_base",
		"colors": {"hair": 4}, "hairstyle": Hairstyles.GIRL_STYLES[0] if girl else Hairstyles.BOY_STYLES[0],
		"extras": false, "height": 1.0, "head": 1.0, "build": 1.0, "eyes": 1.0, "eye_gap": 1.0, "nose": 1.0, "ears": 1.0,
		"mouth": 1.0, "shape": blank_shape(girl), "face": blank_face(girl)}


static func blank_shape(girl: bool) -> Dictionary:
	var out := {}
	for k in SHAPE:
		out[k] = SHAPE[k][2]
	out["girl"] = 1.0 if girl else 0.0
	return out


static func blank_face(girl: bool) -> Dictionary:
	var out := {"eye_style": "plain", "mouth": "smile", "teeth": "none", "lashes": "short" if girl else "none",
		"marks": []}
	for k in FACE_SLIDERS:
		out[k] = FACE_SLIDERS[k][2]
	return out


static func shape_of(hero: Dictionary, key: String) -> float:
	var r: Array = SHAPE[key]
	return clampf(float(hero.get("shape", {}).get(key, r[2])), r[0], r[1])


static func face_of(hero: Dictionary, key: String):
	var f: Dictionary = hero.get("face", {}) if hero.get("face") is Dictionary else {}
	if FACE_SLIDERS.has(key):
		var r: Array = FACE_SLIDERS[key]
		return clampf(float(f.get(key, r[2])), r[0], r[1])
	return f.get(key, blank_face(is_girl(hero))[key])


static func is_girl(hero: Dictionary) -> bool:
	# On hero_base, the girl slider past the middle; on the older human kids, the girl body
	var body := str(hero.get("body", ""))
	if body == "hero_base":
		return shape_of(hero, "girl") >= 0.5
	return body == "human_girl"


static func sliders(hero: Dictionary) -> bool:
	# Their body is shaped by sliders (hero_base)
	return bool(body_of(hero).get("sliders", false))


static func styles_for(hero: Dictionary) -> Array:
	# The hairstyles the creator offers them: the girls' ten or the boys' ten
	return Hairstyles.GIRL_STYLES if is_girl(hero) else Hairstyles.BOY_STYLES


static func migrate(hero: Dictionary) -> Dictionary:
	# Every older hero becomes hero_base. One on the human kids (Nov 7 to Dec 3 2026) keeps girl or boy (the girl
	# slider at 1 or 0), their hairstyle, skin and hair colours. One made before the human kids (any other body) is a
	# girl or a boy by their pronouns (or, for they/them, by the body they had), with the nearest of the new
	# hairstyles and a skin tone instead of a fur colour. Their name, pronouns, sizes, clothes colours and skin stay.
	var h := hero.duplicate(true)
	var body := str(h.get("body", "hippo"))
	if body in BODY_ORDER:
		_fill_sliders(h, is_girl(h))
		return h
	if body in OLD_HUMANS:
		var was_girl := body == "human_girl"
		h["body"] = "hero_base"
		_fill_sliders(h, was_girl)
		h.shape["girl"] = 1.0 if was_girl else 0.0
		return h
	var pronouns := str(h.get("pronouns", "they"))
	var girl := pronouns == "she" or (pronouns == "they" and body in GIRLISH)
	h["body"] = "hero_base"
	_fill_sliders(h, girl)
	h.shape["girl"] = 1.0 if girl else 0.0
	var old := int(h.get("hairstyle", 0))
	var style := int(Hairstyles.TO_NEW.get(old, -1)) if old < Hairstyles.NEW else old
	h["hairstyle"] = style if style >= Hairstyles.NEW else (Hairstyles.GIRL_STYLES[0] if girl else Hairstyles.BOY_STYLES[3])
	var colors: Dictionary = h.get("colors", {})
	if colors.has("fur") and not int(colors.fur) in SKIN_TONES:
		colors.erase("fur")                     # a purple fur colour isn't a skin tone: back to their own
	h["colors"] = colors
	h["extras"] = false
	return h


static func _fill_sliders(h: Dictionary, girl: bool) -> void:
	# Any slider or pick a hero doesn't have yet, from a fresh one (an old "build" of 0.8 to 1.3 becomes the build
	# slider, as hero_base's build is a blend shape and not a bone scale)
	var shape: Dictionary = h.get("shape", {}) if h.get("shape") is Dictionary else {}
	var fresh := blank_shape(girl)
	if not shape.has("build") and h.has("build"):
		fresh["build"] = clampf((float(h.build) - 1.0) / 0.3, -1.0, 1.0)
	fresh.merge(shape, true)
	h["shape"] = fresh
	h["build"] = 1.0
	var face: Dictionary = h.get("face", {}) if h.get("face") is Dictionary else {}
	var fresh_face := blank_face(girl)
	fresh_face.merge(face, true)
	h["face"] = fresh_face


static func body_of(hero: Dictionary) -> Dictionary:
	return BODIES.get(str(hero.get("body", "hippo")), BODIES.hippo)


static func choices(hero := {}) -> Array:
	# The bodies the creator offers: a girl or a boy (and any secret body found, should one come back one day)
	var out := BODY_ORDER.duplicate()
	for id in SECRET_ORDER:
		if found(id):
			out.append(id)
	return out


static func is_secret(id: String) -> bool:
	return SECRETS.has(id)


static func found(id: String) -> bool:
	# A secret body is found for good once its condition's been met (Creator.check_secrets keeps it in the save)
	var game := _autoload("Game")
	if game and game.has_item("secret:" + id):
		return true
	return meets(id)


static func meets(id: String) -> bool:
	var how: Dictionary = SECRETS.get(id, {})
	var dialogue := _autoload("Dialogue")
	var game := _autoload("Game")
	if how.has("flag") and dialogue and dialogue.flags.has(how.flag):
		return true
	if how.has("item") and game and game.has_item(how.item):
		return true
	return false


static func _autoload(name: String) -> Node:
	# (Autoloads, looked up by path: this is a plain class, which can't name them directly)
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(name) if tree else null


static func model_path(hero: Dictionary) -> String:
	return body_of(hero).model


static func display_name(hero: Dictionary) -> String:
	var n := str(hero.get("name", "")).strip_edges()
	return n if n != "" else "You"


static func pronoun(hero: Dictionary, word: String) -> String:
	return str(PRONOUNS.get(str(hero.get("pronouns", "they")), PRONOUNS.they).get(word, word))


static func random() -> Dictionary:
	# "Surprise me!": a whole new look (keeping their name and pronouns, which the creator puts back)
	var h := blank(randf() < 0.5)
	for part in COLOR_PARTS:
		if randf() < 0.75:
			h.colors[part] = 1 + randi() % SWATCHES.size()
	h.colors["fur"] = SKIN_TONES[randi() % SKIN_TONES.size()]
	var styles := styles_for(h)
	h.hairstyle = styles[randi() % styles.size()]
	h.extras = randf() < 0.4
	for s in SIZES:
		h[s] = snappedf(randf_range(SIZES[s][0], SIZES[s][1]), 0.05)
	h["build"] = 1.0                                 # (hero_base's build is its slider)
	FaceSculpt.random_into(h)
	# hero_base's sliders and picks: mostly near the middle, so a surprise still looks like a kid
	for k in SHAPE:
		if k != "girl":
			var r: Array = SHAPE[k]
			h.shape[k] = snappedf(lerpf(float(r[2]), randf_range(r[0], r[1]), 0.6), 0.05)
	for k in FACE_SLIDERS:
		var r: Array = FACE_SLIDERS[k]
		h.face[k] = snappedf(lerpf(float(r[2]), randf_range(r[0], r[1]), 0.5), 0.05)
	h.face["eye_style"] = EYE_STYLES.keys()[randi() % EYE_STYLES.size()]
	h.face["mouth"] = MOUTHS.keys()[randi() % MOUTHS.size()]
	h.face["teeth"] = TEETH.keys()[randi() % TEETH.size()]
	h.face["lashes"] = LASHES.keys()[randi() % LASHES.size()]
	h.face["marks"] = MARKS.keys().filter(func(_m: String) -> bool: return randf() < 0.15)
	return h


static func apply(model: Node3D, hero: Dictionary, outfit: Dictionary) -> void:
	# Dress and shape a model as this hero: their outfit, colours, hairstyle, extras and size
	if bool(body_of(hero).get("sliders", false)):
		_apply_sliders(model, hero, outfit)
		return
	var body := body_of(hero)
	var who: String = body.char
	var colors: Dictionary = Skins.colors_of(hero)           # the creator's colours, with a skin on top (scripts/skins.gd)
	# Their hair: their body's own, or a new style in their hair colour (and the body's own hair hidden). The clothes
	# are fitted with these parts gone, and a hat goes over the hairstyle.
	var hidden := []
	var style := int(hero.get("hairstyle", 0))
	if style > 0 and not body.hair.is_empty() and not body.get("hair_base", false):
		hidden.append_array(body.hair)
	if not bool(hero.get("extras", false)):
		hidden.append_array(body.extras)
	var hair_color := _hair_color(model, body, colors)
	var gone := Clothes.dress(model, who, outfit, {}, hidden, Hairstyles.build(style, hair_color))
	var own_looks: Dictionary = Clothes.OWN_LOOKS.get(who, {})
	var own_clothes: Dictionary = Clothes.OWN_CLOTHES.get(who, {})
	for part in colors:
		var pick := int(colors[part])
		if pick <= 0:
			continue
		var c: Color = SWATCHES[(pick - 1) % SWATCHES.size()]
		var names: Array = []
		match part:
			"brows":
				names = BROWS
			"top", "bottoms":
				if not outfit.has(part):                    # a bought top or bottoms has its own colours
					names = own_clothes.get(part, [])
			"shoes":
				if not outfit.has("feet"):
					names = own_clothes.get("feet", [])
			_:
				names = own_looks.get(part, [])
		if not names.is_empty():
			Clothes._recolour(model, names, c)
	Clothes._hide(model, gone)                      # recolouring mustn't bring back anything hidden
	# Size: height scales the whole model (their feet stay on the ground); head and build go on the skeleton
	var h := float(hero.get("height", 1.0))
	model.scale = Vector3(h, h, h)
	var skel := Clothes._skeleton(model)
	var shape := skel.get_node_or_null("BodyShape") as BodyShape
	if shape == null:
		shape = BodyShape.new()
		shape.name = "BodyShape"
		skel.add_child(shape)
	shape.head = float(hero.get("head", 1.0))
	shape.build = float(hero.get("build", 1.0))
	# Their face: eyes, nose, ears and mouth sculpted bigger or smaller (after the clothes, which fit the body as drawn)
	FaceSculpt.apply(model, body.get("face", {}), hero)


static func _hair_color(model: Node3D, body: Dictionary, colors: Dictionary) -> Color:
	var pick := int(colors.get("hair", 0))
	if pick > 0:
		return SWATCHES[(pick - 1) % SWATCHES.size()]
	# Their body's own hair colour (the alien has none: a soft green)
	var found := Color(0.45, 0.8, 0.4)
	if not body.hair.is_empty():
		Clothes._each_surface(model, [body.hair[0]], func(mesh: MeshInstance3D, i: int, _k: int) -> void:
			found = (mesh.mesh.surface_get_material(i) as StandardMaterial3D).albedo_color)
	return found


# -----------------------------------------------------------------------------
# hero_base: one body shaped by sliders, its face parts and hairstyles shown or hidden
# -----------------------------------------------------------------------------
static func _apply_sliders(model: Node3D, hero: Dictionary, outfit: Dictionary) -> void:
	var body := body_of(hero)
	var who: String = body.char
	var colors: Dictionary = Skins.colors_of(hero)
	# The hairstyle: its own mesh on the model when it's been built, else the code-built one in its place
	var style := int(hero.get("hairstyle", 0))
	var hair_mesh := model.find_child(str(MODEL_HAIR.get(style, "-")), true, false) as MeshInstance3D
	for n in MODEL_HAIR.values():
		var mi := model.find_child(str(n), true, false) as MeshInstance3D
		if mi:
			mi.visible = mi == hair_mesh
	var kit_hair: Node3D = null
	if hair_mesh == null and style > 0:
		var pick := int(colors.get("hair", 4))          # (hero_base's own hair is brown, swatch 4)
		kit_hair = Hairstyles.build(style, SWATCHES[(maxi(pick, 1) - 1) % SWATCHES.size()])
	Clothes.dress(model, who, outfit, {}, [], kit_hair, hair_mesh)
	# The face: the picked parts show, the rest don't
	var show := ["Brows", "Blush"]
	show.append(str(EYE_STYLES.get(str(face_of(hero, "eye_style")), "Eyes Plain")))
	show.append_array(MOUTHS.get(str(face_of(hero, "mouth")), MOUTHS.smile))
	if str(face_of(hero, "mouth")) == "grin":                # teeth only show in an open grin
		show.append_array(TEETH.get(str(face_of(hero, "teeth")), []))
	show.append_array(LASHES.get(str(face_of(hero, "lashes")), []))
	for m in face_of(hero, "marks"):
		if MARKS.has(str(m)):
			show.append(MARKS[str(m)])
	for n in FACE_MESHES:
		var mi := model.find_child(n, true, false) as MeshInstance3D
		if mi:
			mi.visible = n in show
	# Blend shapes on every mesh that has them: the body's shape, then the face's sliders
	var keys := {}
	for k in SHAPE:
		if k != "legs":
			keys[k] = shape_of(hero, k)
	for k in FACE_SLIDERS:
		keys[k] = face_of(hero, k)
	face_limits(keys)
	# a hat that covers the head squashes the hair under it (each hairstyle's "hat" shape)
	keys["hat"] = 1.0 if Clothes.wearing(outfit, "head") in Cosmetics.COVERS else 0.0
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for k in keys:
			var i := m.find_blend_shape_by_name(StringName(k))
			if i >= 0:
				m.set_blend_shape_value(i, float(keys[k]))
	# Colours by material name: skin (a ratio over the painted skin, keeping its shading), and the flat ones
	for part in colors:
		var pick := int(colors[part])
		if pick <= 0:
			continue
		var c: Color = SWATCHES[(pick - 1) % SWATCHES.size()]
		match part:
			"fur":
				_tint_paint(model, ["Skin"], SKIN_WARM.get(pick, c), SKIN_PAINT)
			"hair":
				Clothes._recolour(model, ["Hair"], c)
				# the scalp under every style (tools/hero_base_limits.py): a shade darker, so it reads as the roots
				Clothes._recolour(model, ["Hair Under"], c.darkened(0.1))
			"eyes":
				# an iris never quite white, so the pupil and the shine still show on it (on a white iris the
				# Starry eyes' sparkles read as crosses: the slider-limits check)
				var iris := c.darkened(0.25) if c.get_luminance() > 0.8 else c
				Clothes._recolour(model, ["Iris"], iris)
				Clothes._recolour(model, ["Iris Shimmer"], iris)
			"brows":
				Clothes._recolour(model, BROWS, c)
			"blush":
				Clothes._recolour(model, ["Blush"], c)
			"accent":
				Clothes._recolour(model, ["Hair Tie"], c)
			"top":
				if not outfit.has("top"):
					_tint_paint(model, ["Top"], c, Color(0.85, 0.85, 0.85))
			"bottoms":
				if not outfit.has("bottoms"):
					_tint_paint(model, ["Shorts"], c, Color(0.85, 0.85, 0.85))
			"shoes":
				if not outfit.has("feet"):
					Clothes._recolour(model, ["Shoes"], c)
	# Their own shoes are always on, so the bare feet under them never show (they'd poke through at the toes); moon
	# boots go over the whole foot, shoes and all
	var hide := ["Feet"]
	if Clothes.wearing(outfit, "feet") in BOOTS:
		hide.append("Shoes")
	Clothes._hide(model, hide)
	# Size: height scales the whole model; head on the skeleton (BodyShape); legs scale the thighs and lift the hips
	# so the feet stay on the ground
	var h := float(hero.get("height", 1.0))
	model.scale = Vector3(h, h, h)
	var legs := shape_of(hero, "legs")
	model.set_meta("leg_lift", LEG_LIFT * (legs - 1.0) * h)
	model.position.y = float(model.get_meta("leg_lift"))     # (the player adds its own offsets to this: player.gd)
	var skel := Clothes._skeleton(model)
	if skel:
		var shape := skel.get_node_or_null("BodyShape") as BodyShape
		if shape == null:
			shape = BodyShape.new()
			shape.name = "BodyShape"
			skel.add_child(shape)
		shape.head = float(hero.get("head", 1.0))
		shape.build = 1.0
		shape.legs = legs


static func face_limits(keys: Dictionary) -> void:
	# The face sliders as the model's blend shapes want them, so no two of them at their ends break the face:
	#   - eye_lids: the lid shape squashes the eye from the top by an amount drawn for an eye at size 1, so on a bigger
	#     or smaller eye it's scaled with the eye (else the whites, irises and pupils stop at different heights)
	#   - eye_spacing: held where a big eye stays off the nose and on the face (EYE_INNER, EYE_OUTER)
	#   - lopsided: softened as the smile goes down, so a frown with a lopsided grin doesn't squash into a slash
	var size := float(keys.get("eye_size", 0.0))
	var grow := 1.0 + EYE_GROW * size
	if keys.has("eye_lids"):
		keys["eye_lids"] = float(keys["eye_lids"]) * grow
	if keys.has("eye_spacing"):
		var half := EYE_HALF * grow
		var lo := (EYE_INNER + half - EYE_MID) / EYE_STEP
		var hi := (EYE_OUTER - half - EYE_MID) / EYE_STEP
		keys["eye_spacing"] = clampf(float(keys["eye_spacing"]), maxf(lo, -1.0), minf(hi, 1.0))
	if keys.has("lopsided"):
		var smile := float(keys.get("smile", 0.0))
		keys["lopsided"] = float(keys["lopsided"]) * lerpf(0.35, 1.0, clampf((smile + 1.0) / 1.4, 0.0, 1.0))


static func _tint_paint(model: Node3D, names: Array, want: Color, painted: Color) -> void:
	# A painted (textured) part in a new colour: its texture times want / painted, worked out in linear light, so the
	# painting's shading stays and its average comes out as the colour wanted
	var lw := want.srgb_to_linear()
	var lp := painted.srgb_to_linear()
	var ratio := Color(lw.r / maxf(lp.r, 0.001), lw.g / maxf(lp.g, 0.001), lw.b / maxf(lp.b, 0.001)).linear_to_srgb()
	Clothes._each_surface(model, names, func(mesh: MeshInstance3D, i: int, _k: int) -> void:
		var base := mesh.mesh.surface_get_material(i) as StandardMaterial3D
		if base == null:
			return
		var m := base.duplicate() as StandardMaterial3D
		m.albedo_color = ratio if base.albedo_texture else want
		mesh.set_surface_override_material(i, m))
