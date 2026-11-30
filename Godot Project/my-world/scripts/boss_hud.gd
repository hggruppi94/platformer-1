extends CanvasLayer

# Autoload "BossHud": every boss's own big health bar along the bottom of the screen, edge to edge, with its name over
# it, and a short intro cutscene the first time each boss's fight starts (Hayden, 30 Nov 2026: "each boss has a
# cutscene and a personal stylized health bar that goes to the edge of the screen like dark souls").
#
# Read first (open-source Godot boss bars and cutscenes, compared before writing this):
#   - the "lost HP catches up late" gauge (uhiyama-lab's Godot HP bar notes, and every Souls-like): a pale chip bar
#     stays where the health was for a moment, then slides down to it. We do that.
#   - Astridson/godot-segmented-bar: a bar cut into phases. The Agent of Chaos gets phase marks on his.
#   - filloax/boss-hp-bars: a bar style per boss, picked from a table. THEMES below is our table.
#   - ramokz/phantom-camera and nezvers/Godot_cutscene_system: camera tweens and a list of cutscene steps. We already
#     have a shot-list player of our own (scripts/place_intro.gd: the crack cutscenes and the opening use it), so the
#     intros reuse it instead of adding an addon.
#
# How a boss joins in: scripts/boss_bar.gd (the little meter most bosses already have over their heads) and the Gloop
# King's goo meter (scripts/gloop_king.gd, and his cousins) call track() when they're made. Nothing else in a boss
# changes. A tracked thing has `hud_near` (the fight is on and the player is close: when its old floating meter
# would show) and `hud_fill` (0..1). The floating meter hides while the big bar is showing.
#
# A boss can also have a method boss_fighting() -> bool: the intro waits for it (a sleeping guardian, the Seraph
# before it wakes). Without one, being close is enough.
#
# The intro (first time only, flag "boss_intro_<id>"): black bars, a glide round to the boss's face, a little roar
# (a shake is fine here: the player can't move: Hayden, 28 Nov 2026), its name and a few words, and back to the
# player's camera. About 5 seconds. Jump, Interact or Accept skips it (after a moment). The boss and every enemy are
# frozen while it plays, and the player can't be hurt. Nothing waits on the clock: it starts when the fight does.
# No spoilers: the words only say who the boss is, never what happens next.

const PlaceIntro := preload("res://scripts/place_intro.gd")
const FLAG := "boss_intro_"

# Per boss (by its script's name; guardians by their place): its bar's look.
#   style: the pattern along the bar (see _unit), colour: the health, trim: the frame and name,
#   words: under its name in the intro (5 words or fewer), phases: marks on the bar (fractions of its health)
const THEMES := {
	"gloop_king": {"style": "goo", "colour": Color(0.55, 0.85, 0.15), "trim": Color(1.0, 0.82, 0.3),
		"words": "Ruler of all Gloops"},
	"frost_gloop": {"style": "frost", "colour": Color(0.55, 0.82, 1.0), "trim": Color(0.88, 0.96, 1.0),
		"words": "The frost walrus"},
	"riptide_gloop": {"style": "bubbles", "colour": Color(0.25, 0.7, 0.95), "trim": Color(1.0, 0.8, 0.45),
		"words": "The grumpy pufferfish"},
	"glorp_mother": {"style": "goo", "colour": Color(0.72, 0.35, 0.95), "trim": Color(1.0, 0.55, 0.8),
		"words": "Mother of all Glorps"},
	"time_goblin_boss": {"style": "clock", "colour": Color(0.95, 0.68, 0.25), "trim": Color(0.75, 0.5, 0.25),
		"words": "Keeper of the Clockwork Tower"},
	"dawn_snatcher": {"style": "feather", "colour": Color(1.0, 0.78, 0.35), "trim": Color(0.3, 0.75, 0.8),
		"words": "Thief of the dawn"},
	"crocodillo_boss": {"style": "rock", "colour": Color(0.85, 0.55, 0.35), "trim": Color(0.62, 0.55, 0.5),
		"words": "Boss of Boulder Canyon"},
	"stormram": {"style": "storm", "colour": Color(0.6, 0.7, 1.0), "trim": Color(1.0, 0.95, 0.5),
		"words": "The thundercloud ram"},
	"guardian_star_well": {"style": "moth", "colour": Color(0.55, 0.62, 1.0), "trim": Color(0.95, 0.9, 1.0),
		"words": "Guardian of the Star Well"},
	"guardian_bubble_spring": {"style": "bubbles", "colour": Color(0.45, 0.85, 0.7), "trim": Color(0.8, 1.0, 0.9),
		"words": "Guardian of the Bubble Spring"},
	"guardian_kite_hill": {"style": "ribbon", "colour": Color(1.0, 0.45, 0.4), "trim": Color(1.0, 0.85, 0.4),
		"words": "Guardian of Kite Hill"},
	"starhorn": {"style": "glory", "colour": Color(1.0, 0.85, 0.45), "trim": Color(1.0, 0.97, 0.8),
		"words": "Watcher of the summit"},
	"old_ember": {"style": "ember", "colour": Color(1.0, 0.5, 0.18), "trim": Color(0.45, 0.32, 0.3),
		"words": "Sleeper under the volcano"},
	"centipede_boss": {"style": "legs", "colour": Color(0.85, 0.45, 1.0), "trim": Color(0.55, 1.0, 0.6),
		"words": "Will you stay?"},
	"captain_glitch": {"style": "glitch", "colour": Color(1.0, 0.3, 0.8), "trim": Color(0.45, 0.9, 1.0),
		"words": "Knight of the fading city"},
	"chaos_giant": {"style": "chaos", "colour": Color(0.95, 0.35, 0.5), "trim": Color(0.75, 0.6, 1.0),
		"words": "Stand tall!", "phases": [2.0 / 3.0, 1.0 / 3.0]},
	"big_buzz": {"style": "buzz", "colour": Color(0.45, 0.95, 1.0), "trim": Color(1.0, 0.9, 0.3),
		"words": "Boss of the Fizzlers"},
	"off_beat": {"style": "music", "colour": Color(1.0, 0.55, 0.3), "trim": Color(0.6, 0.38, 0.22),
		"words": "Stuck between two beats"},
	"the_hush": {"style": "hush", "colour": Color(0.62, 0.55, 0.9), "trim": Color(0.85, 0.85, 1.0),
		"words": "Swallower of moments"},
	"the_gloam": {"style": "gloam", "colour": Color(0.95, 0.75, 0.55), "trim": Color(0.55, 0.45, 0.85),
		"words": "Ghost of the dusk"},
}
const PLAIN := {"style": "stars", "colour": Color(1.0, 0.5, 0.6), "trim": Color(1.0, 0.85, 0.4), "words": ""}


# Each boss's own film: the camera moves before its name (see _move), the name shot, its ring style (scripts/
# shock_ring.gd), what it does as its name comes up (_beat), sounds, and the lens's grade (tint, exposure).
const INTROS := {
	"gloop_king": {"moves": ["crane_down", "rise_up"], "name": "low_hero", "ring": "goo", "beat": "squash",
		"sound": "gloop_giggle", "tint": Color(0.7, 0.9, 0.3)},
	"frost_gloop": {"moves": ["ground_rush", "orbit"], "name": "snap", "ring": "frost", "beat": "slam",
		"tint": Color(0.7, 0.85, 1.0), "exposure": 0.75, "shake": 0.6},
	"riptide_gloop": {"moves": ["top_down", "orbit"], "name": "dutch", "ring": "tide", "beat": "grow",
		"sound": "bubbles", "tint": Color(0.4, 0.75, 1.0)},
	"glorp_mother": {"moves": ["rise_up", "dolly_zoom"], "name": "low_hero", "ring": "goo", "beat": "grow",
		"sound": "gloop_giggle", "tint": Color(0.8, 0.5, 1.0)},
	"time_goblin_boss": {"moves": ["orbit", "push_in"], "name": "snap", "ring": "chime", "beat": "spin",
		"blip": "tick", "tint": Color(1.0, 0.75, 0.4)},
	"dawn_snatcher": {"moves": ["high_wide", "ground_rush"], "name": "dutch", "ring": "dawn", "beat": "rise",
		"blip": "whoosh", "tint": Color(1.0, 0.8, 0.5)},
	"crocodillo_boss": {"moves": ["ground_rush", "push_in"], "name": "low_hero", "ring": "rubble", "beat": "slam",
		"tint": Color(1.0, 0.7, 0.5), "shake": 0.75},
	"stormram": {"moves": ["high_wide", "dolly_zoom"], "name": "snap", "ring": "gust", "beat": "shiver",
		"blip": "buzz", "tint": Color(0.65, 0.75, 1.0), "shake": 0.6},
	"guardian_star_well": {"moves": ["top_down", "rise_up"], "name": "low_hero", "ring": "moth", "beat": "rise",
		"blip": "sparkle", "tint": Color(0.6, 0.65, 1.0)},
	"guardian_bubble_spring": {"moves": ["orbit", "rise_up"], "name": "snap", "ring": "bubble", "beat": "grow",
		"sound": "bubbles", "tint": Color(0.5, 0.95, 0.8)},
	"guardian_kite_hill": {"moves": ["high_wide", "orbit"], "name": "dutch", "ring": "ribbon", "beat": "spin",
		"blip": "whoosh", "tint": Color(1.0, 0.6, 0.5)},
	"starhorn": {"moves": ["crane_down", "dolly_zoom"], "name": "low_hero", "ring": "star", "beat": "rise",
		"blip": "chime", "tint": Color(1.0, 0.9, 0.6), "exposure": 0.85},
	"old_ember": {"moves": ["ground_rush", "rise_up"], "name": "dutch", "ring": "lava", "beat": "slam",
		"sound": "steam", "tint": Color(1.0, 0.55, 0.3), "exposure": 0.9, "shake": 0.7},
	"centipede_boss": {"moves": ["over_shoulder", "orbit"], "name": "snap", "ring": "rubble", "beat": "shiver",
		"sound": "centipede_skitter", "tint": Color(0.8, 0.55, 1.0)},
	"captain_glitch": {"moves": ["orbit", "push_in", "top_down"], "name": "dutch", "ring": "glitch", "beat": "flicker",
		"blip": "buzz", "tint": Color(1.0, 0.45, 0.9)},
	"chaos_giant": {"moves": ["over_shoulder", "rise_up"], "name": "low_hero", "ring": "chaos", "beat": "grow",
		"tint": Color(0.95, 0.4, 0.6), "shake": 0.8},
	"big_buzz": {"moves": ["top_down", "orbit"], "name": "snap", "ring": "static", "beat": "shiver",
		"blip": "buzz", "tint": Color(0.5, 0.95, 1.0)},
	"off_beat": {"moves": ["orbit", "dolly_zoom"], "name": "dutch", "ring": "beat", "beat": "sway",
		"blip": "tick", "tint": Color(1.0, 0.65, 0.4)},
	"the_hush": {"moves": ["over_shoulder", "dolly_zoom"], "name": "close", "ring": "hush", "beat": "flicker",
		"tint": Color(0.7, 0.65, 0.95), "exposure": 0.9, "flash": false, "shake": 0.25},
	"the_gloam": {"moves": ["high_wide", "rise_up"], "name": "dutch", "ring": "gloom", "beat": "flicker",
		"tint": Color(0.9, 0.7, 0.6)},
}
const INTRO_PLAIN := {"moves": ["high_wide"], "name": "snap", "ring": "plain", "beat": "squash"}

const CHIP_WAIT := 0.55          # the pale "just lost" bit waits this long, then slides down
const CHIP_SPEED := 0.45         # bar widths a second
const SLIDE := 0.35              # seconds to slide on or off the screen
const SWEEP := 0.9               # seconds to fill up when a fight starts

var intros := true               # tests turn them off
var force := false               # play intros even headless (capture tools)
var cut: CanvasLayer             # the intro's cutscene player (scripts/place_intro.gd)
var current: Dictionary = {}     # the boss on the bar: {boss, src, id, title, height}
var _tracked: Array = []
var _bar: Control
var _name: Label
var _shown := 0.0                # 0 off the screen .. 1 on
var _fill := 1.0                 # what the bar shows
var _chip := 1.0
var _chip_wait := 0.0
var _sweep := 1.0                # 0..1 while it fills up at the start of a fight
var _t := 0.0
var _intro_boss: Node3D
var _lights: Array = []          # the intro's key and rim lights
var _frozen: Array = []          # [node, its old process mode] while an intro plays


func _ready() -> void:
	layer = 3
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_bar = Control.new()
	_bar.name = "Boss Bar"
	_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.add_theme_font_override("font", UiStyle.font())
	_name.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.1))
	_name.add_theme_constant_override("outline_size", 10)
	_bar.add_child(_name)
	cut = PlaceIntro.new()
	cut.name = "Boss Intro"
	add_child(cut)
	cut.done.connect(_intro_done)
	visible = false


# -----------------------------------------------------------------------------
# Bosses
# -----------------------------------------------------------------------------
func track(boss: Node3D, src: Object, title: String, height: float) -> void:
	# src has hud_near and hud_fill (scripts/boss_bar.gd, scripts/gloop_king.gd)
	if boss == null:
		return
	for e in _tracked:
		if e.boss == boss:
			e.src = src
			e.title = title
			return
	_tracked.append({"boss": boss, "src": src, "id": id_of(boss), "title": title, "height": maxf(height, 1.5)})


static func id_of(boss: Node) -> String:
	var s := boss.get_script() as Script
	var id := s.resource_path.get_file().get_basename() if s else str(boss.name).to_snake_case()
	if id == "guardian":
		id += "_" + str(boss.get("id"))
	return id


static func theme_of(id: String) -> Dictionary:
	return THEMES.get(id, PLAIN)


func owns(boss: Node) -> bool:
	# The big bar is showing this boss (its floating meter hides)
	return not current.is_empty() and current.boss == boss and _shown > 0.0


func showing() -> bool:
	return visible and _shown > 0.0 and not current.is_empty()


func room() -> float:
	# How much of the bottom of the screen the bar takes (the HUD's messages sit above it)
	return (_height() + _margin() + _name_size() * 1.4) * _shown if showing() else 0.0


func intro_playing() -> bool:
	return cut.playing()


func seen_intro(id: String) -> bool:
	return Dialogue.flags.has(FLAG + id)


func _alive(e: Dictionary) -> bool:
	return is_instance_valid(e.boss) and e.boss.is_inside_tree() and is_instance_valid(e.src)


func _engaged(e: Dictionary) -> bool:
	if not _alive(e) or e.boss.get("defeated") == true or not e.boss.can_process():
		return false
	return e.src.get("hud_near") == true


func _fighting(e: Dictionary) -> bool:
	return not e.boss.has_method("boss_fighting") or e.boss.call("boss_fighting") == true


func _pick() -> Dictionary:
	# The closest boss whose fight is on
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var best: Dictionary = {}
	var best_d := INF
	for e in _tracked:
		if not _engaged(e):
			continue
		var d: float = (e.boss as Node3D).global_position.distance_to(p.global_position) if p else 0.0
		if d < best_d:
			best_d = d
			best = e
	return best


func _quiet() -> bool:
	# Nothing else on the screen: no talking, menus, other cutscenes
	var tree := get_tree()
	if tree.paused or Dialogue.is_active() or Creator.is_open() or PlayerMenu.is_open():
		return false
	return tree.get_first_node_in_group("player") != null


func _process(delta: float) -> void:
	_t += delta
	_tracked = _tracked.filter(_alive)
	if cut.playing():
		visible = false
		return
	var pick := _pick() if _quiet() else {}
	var others := not get_tree().get_nodes_in_group("cutscene_playing").is_empty()
	if not pick.is_empty() and not others and _intro_due(pick):
		_play_intro(pick)
		return
	if not pick.is_empty() and (current.is_empty() or pick.boss != current.boss):
		current = pick
		_fill = clampf(float(pick.src.get("hud_fill")), 0.0, 1.0)
		_chip = _fill
		_sweep = 0.0
		_name.text = str(pick.title)
	var want := 0.0 if pick.is_empty() or others else 1.0
	_shown = move_toward(_shown, want, delta / SLIDE)
	if _shown <= 0.0 and pick.is_empty():
		current = {}
	visible = _shown > 0.0
	if not visible:
		return
	if _alive(current):
		var f := clampf(float(current.src.get("hud_fill")), 0.0, 1.0)
		if f < _fill - 0.0001:
			_chip = maxf(_chip, _fill)
			_chip_wait = CHIP_WAIT
		elif f > _fill:
			_chip = f                                     # healed or wound back up (Tock): no pale bit
		_fill = f
	if _chip_wait > 0.0:
		_chip_wait -= delta
	else:
		_chip = move_toward(_chip, _fill, CHIP_SPEED * delta)
	_sweep = minf(1.0, _sweep + delta / SWEEP)
	_bar.queue_redraw()


# -----------------------------------------------------------------------------
# The intro
# -----------------------------------------------------------------------------
func _intro_due(e: Dictionary) -> bool:
	if not intros or seen_intro(e.id) or not _fighting(e):
		return false
	return force or DisplayServer.get_name() != "headless"


func _play_intro(e: Dictionary) -> void:
	Dialogue.set_flag(FLAG + e.id)
	_intro_boss = e.boss
	current = {}
	_shown = 0.0
	visible = false
	_freeze(true)
	_light(e.boss, theme_of(e.id).colour, float(e.height))
	cut.play(intro_shots(e), intro_look(e.id))


func intro_shots(e: Dictionary) -> Array:
	# The boss's own film (INTROS): its camera moves, a riser, then its name shot with a boom, a flash, a shake, its
	# own ring rolling out and its own beat, and back to the player's camera
	var boss := e.boss as Node3D
	var plan := intro_of(e.id)
	var c := _frame(e)
	var theme := theme_of(e.id)
	var list: Array = []
	for m in plan.moves:
		var shot := _move(str(m), c)
		if shot.has("start"):
			shot["start"] = _clear(boss, c.face, shot.start)
		list.append(shot)
	if not list.is_empty() and not list[0].has("start"):
		list[0]["start"] = list[0]["from"].lerp(c.face, 0.08) + Vector3.UP * 0.4   # a cut, then a slow drift
		list[0]["start_look"] = list[0]["look"]
		list[-1]["call"] = func() -> void: Audio.play("intro_riser", -6.0, 0.0)
	var named := _move(str(plan.name), c)
	named["title"] = str(e.title)
	named["caption"] = str(theme.get("words", ""))
	named["plate"] = {"colour": theme.colour, "trim": theme.trim}
	named["shake"] = float(plan.get("shake", 0.45))
	named["flash"] = Color(theme.trim.r, theme.trim.g, theme.trim.b) if plan.get("flash", true) else null
	named["call"] = _roar.bind(boss, theme, plan, c.h)
	if named["flash"] == null:
		named.erase("flash")
	list.append(named)
	var old := get_viewport().get_camera_3d()
	list.append({"from": old.global_position if old else c.face + c.f * c.d, "time": 1.0, "fov": old.fov if old else 60.0,
		"look": (old.global_position - old.global_basis.z * 10.0) if old else c.face, "roll": 0.0, "ease": "in"})
	return list


static func intro_of(id: String) -> Dictionary:
	return INTROS.get(id, INTRO_PLAIN)


func intro_look(id: String) -> Dictionary:
	# The lens pass over the whole intro, graded towards the boss's own colour (a bright snowy place a bit darker)
	var plan := intro_of(id)
	var look := {"film": true, "tint": plan.get("tint", theme_of(id).colour)}
	if plan.has("exposure"):
		look["exposure"] = float(plan.exposure)
	return look


func _frame(e: Dictionary) -> Dictionary:
	# Where everything is, in the boss's own frame: f towards the player (flat), s to the side, its real size (from
	# what's drawn: the height a boss passes for its meter can be far off) and a distance that fits it in
	var boss := e.boss as Node3D
	var box := _drawn_box(boss)
	var h := maxf(float(e.height), box.size.y) if box.size != Vector3.ZERO else float(e.height)
	var r := maxf(box.size.x, box.size.z) * 0.5 if box.size != Vector3.ZERO else h * 0.5
	var at := boss.global_position
	if box.size != Vector3.ZERO:
		at = Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var f := (p.global_position - at) if p else Vector3.FORWARD
	f.y = 0.0
	if f.length() < 0.1:
		f = Vector3.FORWARD
	f = f.normalized()
	return {"boss": boss, "at": at, "h": h, "r": r, "f": f, "s": f.cross(Vector3.UP).normalized(),
		"face": at + Vector3.UP * h * 0.6, "d": clampf(maxf(h * 2.3, r * 3.2), 6.0, 40.0),
		"p": p.global_position if p else at + f * 8.0}


func _drawn_box(boss: Node3D) -> AABB:
	# Everything drawn for the boss, in the world, leaving out anything huge (an arena or a sky it carries round)
	var box := AABB()
	var any := false
	for n in boss.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g.get("transparency") == 1.0:
			continue
		var b := g.global_transform * g.get_aabb()
		if b.size.length() > 60.0 or b.size.length() < 0.01:
			continue
		box = b if not any else box.merge(b)
		any = true
	return box if any else AABB()


func _move(kind: String, c: Dictionary) -> Dictionary:
	# One camera move, by name (INTROS). Every spot is pulled in front of walls (_clear).
	var at: Vector3 = c.at
	var h: float = c.h
	var f: Vector3 = c.f
	var s: Vector3 = c.s
	var face: Vector3 = c.face
	var d: float = c.d
	var up := Vector3.UP
	var b: Node3D = c.boss
	match kind:
		"high_wide":      # the establishing shot: high and wide, a long lens drifting in
			return {"from": _clear(b, face, at + f * d * 1.5 + s * d * 0.7 + up * h * 2.2), "look": at + up * h * 0.3,
				"time": 1.6, "fov": 48.0, "handheld": 0.2}
		"crane_down":     # from right up over it down to its level
			var top := _clear(b, face, at + f * d * 0.4 + up * h * 3.5)
			return {"start": top, "start_look": at, "from": _clear(b, face, at + f * d * 0.9 - s * d * 0.25 + up * h * 0.5),
				"look": face, "time": 1.8, "fov": 55.0, "ease": "out"}
		"ground_rush":    # skimming low over the ground at it
			return {"start": _clear(b, face, at + f * d * 2.0 + s * d * 0.15 + up * 0.5), "start_look": face,
				"from": _clear(b, face, at + f * d * 0.75 + up * 0.6), "look": face, "time": 1.4, "fov": 72.0,
				"ease": "in", "handheld": 0.5}
		"orbit":          # a half circle round it
			return {"from": _clear(b, face, at - s * d * 0.9 + up * h * 0.7), "look": face, "time": 1.9, "orbit": 150.0,
				"fov": 58.0, "handheld": 0.15}
		"rise_up":        # from its feet up to its face
			var low := _clear(b, face, at + f * d * 0.55 + s * d * 0.2 + up * 0.35)
			return {"start": low, "start_look": at + up * 0.2, "from": low + up * h * 0.25, "look": face,
				"time": 1.7, "fov": 50.0, "ease": "smooth"}
		"dolly_zoom":     # the lens widens as the camera pushes in, so the world stretches behind it
			return {"start": _clear(b, face, at + f * d * 1.6 + up * h * 0.6), "start_look": face, "fov": 74.0,
				"from": _clear(b, face, at + f * d * 0.55 + up * h * 0.6), "look": face, "time": 1.8, "dof": true}
		"top_down":       # looking straight down on it, turning
			return {"start": at + up * maxf(h * 4.0, 12.0) + f * 0.6, "start_look": at,
				"from": _clear(b, face, at + up * maxf(h * 3.0, 9.0) + f * d * 0.4 + s * d * 0.2), "look": at,
				"time": 1.6, "fov": 52.0, "roll": 8.0}
		"over_shoulder":  # from behind the player, it looming past them
			var pp: Vector3 = c.p
			return {"start": pp - f * 3.2 + s * 1.1 + up * 1.4, "start_look": face,
				"from": pp - f * 2.2 + s * 0.8 + up * 1.7, "look": face, "time": 1.8, "fov": 46.0, "dof": true,
				"handheld": 0.4}
		"push_in":        # a slow push straight in at its face
			return {"start": _clear(b, face, at + f * d * 1.3 - s * d * 0.3 + up * h * 0.7), "start_look": face,
				"from": _clear(b, face, at + f * d * 0.8 - s * d * 0.15 + up * h * 0.6), "look": face, "time": 1.6,
				"fov": 52.0, "handheld": 0.25}
		# The name shots (aimed a little below the face, so the face sits up out of the way of the name plate)
		"low_hero":       # down low looking up: it towers
			return {"from": _clear(b, face, at + f * d * 0.5 + s * d * 0.18 + up * 0.3), "look": face + up * h * 0.25,
				"time": 2.5, "fov": 44.0, "ease": "snap", "dof": true}
		"snap":           # a sudden punch in at its face on a long lens
			return {"from": _clear(b, face, at + f * d * 0.6 - s * d * 0.1 + up * h * 0.5), "look": face - up * h * 0.3,
				"time": 2.4, "fov": 38.0, "ease": "snap", "handheld": 0.35, "dof": true}
		"dutch":          # tilted and close, hand held: something's wrong
			return {"from": _clear(b, face, at + f * d * 0.62 + s * d * 0.22 + up * h * 0.4), "look": face - up * h * 0.3,
				"time": 2.5, "fov": 40.0, "roll": -14.0, "ease": "snap", "handheld": 0.7}
		"close":          # still and quiet, straight on
			return {"from": _clear(b, face, at + f * d * 0.6 + up * h * 0.55), "look": face - up * h * 0.3, "time": 2.6,
				"fov": 42.0, "ease": "out", "dof": true}
	return {"from": _clear(b, face, at + f * d * 0.55 + up * h * 0.45), "look": face, "time": 2.4}


func _clear(boss: Node3D, look: Vector3, spot: Vector3) -> Vector3:
	# Not inside a wall, the boss's throne or behind a tree. If the way from the boss's face to the spot is blocked,
	# try it higher up and swung round either side, and take the first that's clear; failing that, the one that gets
	# furthest before something's in the way, pulled in front of it.
	var want := look.distance_to(spot)
	var best := spot
	var best_room := -1.0
	var off := spot - look
	for k in [[0.0, 0.0], [0.0, 0.5], [35.0, 0.2], [-35.0, 0.2], [0.0, 1.0], [70.0, 0.4], [-70.0, 0.4], [120.0, 0.6],
			[-120.0, 0.6], [180.0, 0.6]]:
		var o: Vector3 = off.rotated(Vector3.UP, deg_to_rad(float(k[0]))) + Vector3.UP * want * float(k[1])
		var room := _room(boss, look, look + o)
		if room >= o.length() - 0.01:
			return look + o
		if room > best_room:
			best_room = room
			best = look + o.normalized() * maxf(room - 0.6, 1.0)
	return best


func _room(boss: Node3D, from: Vector3, to: Vector3) -> float:
	# How far from the boss's face towards a spot before something solid's in the way (the boss and player don't count)
	var space := boss.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	var skip: Array[RID] = []
	for n in [boss, get_tree().get_first_node_in_group("player")]:
		if n is CollisionObject3D:
			skip.append((n as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit := space.intersect_ray(q)
	return from.distance_to(hit.position) if hit else from.distance_to(to)


func _roar(boss: Node3D, theme: Dictionary, plan := {}, h := 2.0) -> void:
	# The name moment: a deep boom, the boss's own ring rolling out (it hurts nobody), a burst of its colour, a key
	# light in its colour, and its own beat (all made by this node, so they run while the boss is frozen)
	if not is_instance_valid(boss):
		return
	var scene := get_tree().current_scene
	Audio.play("intro_boom", 0.0, 0.0)
	Audio.play_at("stomp", boss.global_position, 4.0, -0.5)
	if str(plan.get("sound", "")) != "":
		Audio.play_at(str(plan.sound), boss.global_position, 2.0, 0.0)
	if str(plan.get("blip", "")) != "":
		Juice.blip(str(plan.blip), 0.6, -3.0)
	ShockRing.spawn(scene, boss.global_position, maxf(h * 2.6, 6.0), theme.colour, 0, 1.3, str(plan.get("ring", "plain")))
	Juice.burst(scene, boss.global_position + Vector3.UP * h * 0.6, theme.colour, 40, 0.16, 7.0, 1.1)
	Juice.burst(scene, boss.global_position + Vector3.UP * h * 0.6, theme.trim, 18, 0.1, 4.0, 1.4)
	_beat(boss, str(plan.get("beat", "squash")), h)


func _light(boss: Node3D, colour: Color, h: float) -> void:
	# A key light in the boss's colour from the player's side and a pale rim light behind it, for the intro only
	_unlight()
	var scene := get_tree().current_scene
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var f := (p.global_position - boss.global_position) if p else Vector3.FORWARD
	f.y = 0.0
	f = f.normalized() if f.length() > 0.1 else Vector3.FORWARD
	for spec in [[f * h * 1.1 + Vector3.UP * h * 1.2, colour.lerp(Color.WHITE, 0.4), 2.2],
			[-f * h * 1.0 + Vector3.UP * h * 1.4, Color(0.85, 0.9, 1.0), 3.0]]:
		var l := OmniLight3D.new()
		l.name = "Boss Intro Light"
		l.light_color = spec[1]
		l.light_energy = spec[2]
		l.omni_range = maxf(h * 3.5, 8.0)
		l.shadow_enabled = false
		scene.add_child(l)
		l.global_position = boss.global_position + spec[0]
		_lights.append(l)


func _unlight() -> void:
	for l in _lights:
		if is_instance_valid(l):
			l.queue_free()
	_lights.clear()


func _beat(boss: Node3D, beat: String, h: float) -> void:
	# What the boss does as its name comes up. Each tween ends exactly where the boss's own look was.
	var v := boss.get_node_or_null("Visual") as Node3D
	if v == null:
		v = boss
	var s := v.scale
	var pos := v.position
	var rot := v.rotation
	var tw := create_tween()
	match beat:
		"rise":       # lifts up and settles
			tw.tween_property(v, "position:y", pos.y + h * 0.18, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(v, "position:y", pos.y, 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		"slam":       # crouches, then pounds down
			tw.tween_property(v, "scale", s * Vector3(1.15, 0.8, 1.15), 0.18)
			tw.tween_property(v, "scale", s * Vector3(0.92, 1.15, 0.92), 0.14).set_trans(Tween.TRANS_BACK)
			tw.tween_property(v, "scale", s, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		"spin":       # a whole turn
			tw.tween_property(v, "rotation:y", rot.y + TAU, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_callback(func() -> void: v.rotation = rot)
		"grow":       # puffs up big
			tw.tween_property(v, "scale", s * 1.25, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(v, "scale", s, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		"shiver":     # a fast shake on the spot
			for i in 8:
				tw.tween_property(v, "position", pos + Vector3((0.06 if i % 2 == 0 else -0.06) * h, 0, 0), 0.04)
			tw.tween_property(v, "position", pos, 0.05)
		"flicker":    # blinks out and in
			for i in 6:
				tw.tween_property(v, "visible", i % 2 == 1, 0.0).set_delay(0.07)
			tw.tween_callback(func() -> void: v.visible = true)
		"sway":       # tick, tock
			for a in [0.22, -0.22, 0.12, 0.0]:
				tw.tween_property(v, "rotation:z", rot.z + a, 0.2).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(func() -> void: v.rotation = rot)
		_:            # squash and stretch
			tw.tween_property(v, "scale", s * Vector3(1.12, 1.18, 1.12), 0.25).set_trans(Tween.TRANS_BACK) \
				.set_ease(Tween.EASE_OUT)
			tw.tween_property(v, "scale", s, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _freeze(on: bool) -> void:
	# Everyone holds still while the boss is shown (and nothing can hurt the player: scenes/player/player.gd)
	if on:
		_frozen.clear()
		for g in ["enemies", "bosses"]:
			for n in get_tree().get_nodes_in_group(g):
				if n.process_mode != Node.PROCESS_MODE_DISABLED and not _frozen.any(func(f): return f[0] == n):
					_frozen.append([n, n.process_mode])
					n.process_mode = Node.PROCESS_MODE_DISABLED
		if is_instance_valid(_intro_boss) and not _frozen.any(func(f): return f[0] == _intro_boss):
			_frozen.append([_intro_boss, _intro_boss.process_mode])
			_intro_boss.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		for f in _frozen:
			if is_instance_valid(f[0]):
				(f[0] as Node).process_mode = f[1]
		_frozen.clear()


func _intro_done() -> void:
	_unlight()
	_freeze(false)
	_intro_boss = null
	_sweep = 0.0                                   # the bar fills up as the fight starts


# -----------------------------------------------------------------------------
# Drawing the bar
# -----------------------------------------------------------------------------
func _height() -> float:
	return float(Settings.hud(30))


func _margin() -> float:
	return float(Settings.hud(22))


func _name_size() -> int:
	return Settings.hud(34)


func _draw_bar() -> void:
	if current.is_empty():
		return
	var theme := theme_of(current.id)
	var size := _bar.size
	var h := _height()
	var drop := (1.0 - ease(_shown, 0.4)) * (h + _margin() + _name_size() * 2.0)
	var top := size.y - _margin() - h + drop
	var col: Color = theme.colour
	var trim: Color = theme.trim
	var style := str(theme.style)
	var w := size.x
	# A soft shade behind the name and the bar, so they read over a bright place (lime goo, snow, the Seraph's light)
	var shade_top := top - _name_size() * 2.2
	_bar.draw_polygon(PackedVector2Array([Vector2(0, shade_top), Vector2(w, shade_top), Vector2(w, size.y),
		Vector2(0, size.y)]), PackedColorArray([Color(0.03, 0.01, 0.06, 0.0), Color(0.03, 0.01, 0.06, 0.0),
		Color(0.03, 0.01, 0.06, 0.6), Color(0.03, 0.01, 0.06, 0.6)]))
	# The band: dark, a little of the boss's colour in it, edge to edge
	_bar.draw_rect(Rect2(0, top - 4, w, h + 8), Color(0.04, 0.02, 0.07, 0.92))
	_bar.draw_rect(Rect2(0, top, w, h), col.darkened(0.82))
	# The pale "just lost" chip, then the health with a shine along its top
	var shown := minf(_fill, ease(_sweep, -2.0))
	var chip := minf(maxf(_chip, shown), 1.0) if _sweep >= 1.0 else shown
	if chip > shown:
		_bar.draw_rect(Rect2(0, top, w * chip, h), col.lightened(0.6).lerp(Color(1, 0.95, 0.85), 0.4))
	if shown > 0.0:
		_bar.draw_rect(Rect2(0, top, w * shown, h), col)
		_bar.draw_rect(Rect2(0, top, w * shown, h * 0.35), col.lightened(0.35))
		_bar.draw_rect(Rect2(0, top + h * 0.78, w * shown, h * 0.22), col.darkened(0.25))
		# Slanted stripes of light sliding slowly along the health, so it never looks like a plain strip
		var sx := fmod(_t * 18.0, 36.0) - 36.0
		while sx < w * shown - h:
			_bar.draw_colored_polygon(PackedVector2Array([Vector2(sx, top + h), Vector2(sx + 12, top + h),
				Vector2(sx + 12 + h * 0.6, top), Vector2(sx + h * 0.6, top)]), Color(1, 1, 1, 0.1))
			sx += 36.0
		_bar.draw_rect(Rect2(w * shown - 3, top, 3, h), Color(1, 1, 1, 0.8))
	for k in theme.get("phases", []):
		var x := w * float(k)
		_bar.draw_rect(Rect2(x - 2, top - 6, 4, h + 12), trim)
	# The frame and the boss's own pattern along it
	_bar.draw_rect(Rect2(0, top - 4, w, 3), trim)
	_bar.draw_rect(Rect2(0, top + h + 1, w, 3), trim.darkened(0.3))
	var step := h * 3.4
	var n := int(ceil(w / step)) + 1
	for i in n:
		_unit(style, Vector2(i * step + step * 0.5, top), h, col, trim, i, false)
	# The name on a tab of its own rising off the bar, left, with the boss's emblem before it
	var fs := _name_size()
	_name.add_theme_font_size_override("font_size", fs)
	_name.add_theme_color_override("font_color", trim.lerp(Color(1, 0.97, 0.88), 0.45))
	var name_w := UiStyle.font().get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tab_h := fs * 1.45
	var tab_r := 24.0 + fs * 1.6 + name_w + fs * 0.6
	var tab := PackedVector2Array([Vector2(0, top - 4), Vector2(0, top - 4 - tab_h), Vector2(tab_r - tab_h * 0.6, top - 4 - tab_h),
		Vector2(tab_r, top - 4)])
	_bar.draw_colored_polygon(tab, col.darkened(0.78).lerp(Color(0.04, 0.02, 0.07), 0.4))
	_bar.draw_polyline(PackedVector2Array([tab[1], tab[2], tab[3]]), trim, 3.0, true)
	_bar.draw_polyline(PackedVector2Array([tab[1] + Vector2(0, 5), tab[2] + Vector2(-3, 5), tab[3] + Vector2(-8, 0)]),
		Color(trim, 0.35), 1.5, true)
	var em := Vector2(24.0 + fs * 0.6, top - 4 - tab_h * 0.5)
	_unit(style, em, fs * 0.9, col, trim, 0, true)
	_name.position = Vector2(em.x + fs * 0.8, top - 4 - tab_h * 0.5 - fs * 0.72)
	_name.size = Vector2(name_w + fs, fs * 1.3)


func _unit(style: String, at: Vector2, h: float, col: Color, trim: Color, i: int, emblem: bool) -> void:
	# One piece of a boss's pattern, sitting on the bar's top edge (at), h high. The emblem by the name is a bigger
	# one standing on its own.
	var c := _bar
	var wob := sin(_t * 2.2 + i * 1.7)
	var y := at.y
	var s := h * (0.55 if emblem else 0.5)
	if emblem:
		c.draw_circle(at, s * 1.05, Color(0.04, 0.02, 0.07, 0.85))
		c.draw_arc(at, s * 1.05, 0, TAU, 32, trim, 2.5, true)
	match style:
		"goo":
			# Drips of goo hanging off the bottom of the bar (or a fat blob for the emblem)
			if emblem:
				c.draw_circle(at + Vector2(0, s * 0.15), s * 0.55, col)
				c.draw_circle(at + Vector2(-s * 0.2, -s * 0.05), s * 0.15, col.lightened(0.5))
			else:
				var len := h * (0.35 + 0.35 * absf(sin(i * 2.3))) * (1.0 + 0.15 * wob)
				var bx := at.x + h * 0.7 * sin(i * 1.3)
				c.draw_rect(Rect2(bx - h * 0.09, y + h + 2, h * 0.18, len), col.darkened(0.1))
				c.draw_circle(Vector2(bx, y + h + 2 + len), h * 0.14, col.darkened(0.1))
				c.draw_circle(Vector2(at.x, y - 2), h * 0.16, col.lightened(0.1))
		"frost":
			var tri := PackedVector2Array([at + Vector2(-s * 0.6, 0), at + Vector2(s * 0.6, 0), at + Vector2(0, -s * 1.6)])
			if emblem:
				for k in 6:
					var a := TAU * k / 6.0
					c.draw_line(at, at + Vector2(cos(a), sin(a)) * s * 0.75, trim, 3.0, true)
			else:
				c.draw_colored_polygon(tri, trim.lerp(col, 0.3))
				var ici := PackedVector2Array([Vector2(at.x - s * 0.35, y + h + 3), Vector2(at.x + s * 0.35, y + h + 3),
					Vector2(at.x, y + h + 3 + s * (1.2 + 0.6 * absf(sin(i * 1.9))))])
				c.draw_colored_polygon(ici, trim.lerp(col, 0.5))
		"bubbles":
			var r := s * (0.7 if emblem else 0.45 + 0.25 * absf(sin(i * 2.1)))
			var bob := Vector2(0, -s * 0.6 - (0.0 if emblem else s * 0.4 * wob))
			c.draw_arc(at + (Vector2.ZERO if emblem else bob), r, 0, TAU, 20, trim, 2.0, true)
			c.draw_circle(at + (Vector2.ZERO if emblem else bob) + Vector2(-r * 0.35, -r * 0.35), r * 0.22, Color(1, 1, 1, 0.8))
		"clock":
			# Cogs along the top, and a clock face for the emblem
			var cr := s * (0.75 if emblem else 0.55)
			var cc := at + (Vector2.ZERO if emblem else Vector2(0, -cr * 0.35))
			var turn := _t * (0.6 if i % 2 == 0 else -0.6)
			for k in 8:
				var a := turn + TAU * k / 8.0
				c.draw_line(cc, cc + Vector2(cos(a), sin(a)) * cr * 1.25, trim, cr * 0.4)
			c.draw_circle(cc, cr, trim)
			c.draw_circle(cc, cr * 0.62, Color(0.98, 0.95, 0.85) if emblem else col.darkened(0.5))
			if emblem:
				c.draw_line(cc, cc + Vector2(0, -cr * 0.5), Color(0.08, 0.05, 0.12), 3.0)
				c.draw_line(cc, cc + Vector2(cr * 0.35, 0), Color(0.08, 0.05, 0.12), 3.0)
		"feather":
			var dir := Vector2(0.45, -1.0).normalized()
			var base := at + (Vector2(-dir.x, -dir.y) * s * 0.7 if emblem else Vector2.ZERO)
			var tip := base + dir * s * (1.6 if emblem else 1.5)
			var mid := base.lerp(tip, 0.5)
			var nrm := Vector2(-dir.y, dir.x) * s * 0.35
			var tint := Color(0.08, 0.08, 0.14) if i % 3 != 0 else trim
			c.draw_colored_polygon(PackedVector2Array([base, mid + nrm, tip, mid - nrm]), tint)
			c.draw_line(base, tip, col if emblem or i % 3 == 0 else trim, 1.5, true)
		"rock":
			var rr := s * (0.75 if emblem else 0.6 + 0.3 * absf(sin(i * 3.1)))
			var pts := PackedVector2Array()
			for k in 7:
				var a := TAU * k / 7.0 + i
				pts.append(at + Vector2(0, 0.0 if emblem else -rr * 0.3) + Vector2(cos(a), sin(a) * 0.8) * rr * (0.8 + 0.25 * sin(k * 2.7 + i)))
			c.draw_colored_polygon(pts, trim)
			c.draw_polyline(pts + PackedVector2Array([pts[0]]), trim.darkened(0.45), 2.0, true)
		"storm":
			var zz := PackedVector2Array()
			var bs := s * (1.0 if emblem else 1.1)
			var o := at + (Vector2(0, -bs * 0.1) if emblem else Vector2(0, -bs * 0.9))
			zz.append(o + Vector2(bs * 0.2, -bs * 0.8))
			zz.append(o + Vector2(-bs * 0.25, bs * 0.05))
			zz.append(o + Vector2(bs * 0.12, bs * 0.05))
			zz.append(o + Vector2(-bs * 0.2, bs * 0.85))
			var flash := 1.0 if emblem or fmod(_t * 1.3 + i * 0.37, 1.0) > 0.12 else 0.2
			c.draw_polyline(zz, Color(trim, flash), 3.0, true)
		"moth":
			var ws := s * (0.75 if emblem else 0.5)
			var flap := 1.0 if emblem else 0.75 + 0.25 * wob
			var o := at + (Vector2.ZERO if emblem else Vector2(0, -ws * 0.7))
			for sx in [-1.0, 1.0]:
				_oval(o + Vector2(sx * ws * 0.55 * flap, -ws * 0.15), Vector2(ws * 0.55 * flap, ws * 0.42), col.lightened(0.2))
				_oval(o + Vector2(sx * ws * 0.4 * flap, ws * 0.35), Vector2(ws * 0.35 * flap, ws * 0.28), trim)
			c.draw_rect(Rect2(o.x - 1.5, o.y - ws * 0.4, 3, ws * 0.9), Color(0.1, 0.06, 0.14))
		"ribbon":
			var pts := PackedVector2Array()
			var rl := s * (1.4 if emblem else 1.3)
			for k in 9:
				var f := k / 8.0
				pts.append(at + Vector2(-rl * 0.5 + rl * f, (0.0 if emblem else -s * 0.5) + sin(f * TAU + _t * 3.0 + i) * s * 0.3))
			c.draw_polyline(pts, col.lightened(0.1) if i % 2 == 0 else trim, s * 0.28, true)
		"glory":
			# Rays of light up from the bar, and an eye in a ring of light for the emblem
			if emblem:
				for k in 12:
					var a := TAU * k / 12.0 + _t * 0.3
					c.draw_line(at + Vector2(cos(a), sin(a)) * s * 0.55, at + Vector2(cos(a), sin(a)) * s * 0.95, trim, 2.0, true)
				_oval(at, Vector2(s * 0.5, s * 0.28), Color(1, 1, 1))
				c.draw_circle(at, s * 0.2, col.darkened(0.2))
				c.draw_circle(at, s * 0.09, Color(0.08, 0.05, 0.12))
			else:
				var ray := s * (1.3 + 0.5 * absf(sin(i * 1.7 + _t)))
				c.draw_line(at, at + Vector2(0, -ray), Color(trim, 0.85), 2.0, true)
				c.draw_circle(at + Vector2(0, -ray), 2.5, trim)
		"ember":
			var fl := s * (1.0 if emblem else 0.9 + 0.35 * absf(wob))
			var o := at + (Vector2(0, fl * 0.45) if emblem else Vector2.ZERO)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(-fl * 0.4, 0), o + Vector2(fl * 0.4, 0),
				o + Vector2(fl * 0.12 * wob, -fl * 1.3)]), col)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(-fl * 0.2, 0), o + Vector2(fl * 0.2, 0),
				o + Vector2(0, -fl * 0.7)]), Color(1.0, 0.9, 0.4))
		"legs":
			if emblem:
				for k in 3:
					c.draw_circle(at + Vector2((k - 1) * s * 0.5, 0), s * 0.28, col)
					for sy in [-1.0, 1.0]:
						c.draw_line(at + Vector2((k - 1) * s * 0.5, 0), at + Vector2((k - 1) * s * 0.5 + s * 0.12, sy * s * 0.65), trim, 2.0, true)
			else:
				var step := sin(_t * 8.0 + i * 1.1) * h * 0.18
				for k in 2:
					var lx := at.x + (k - 0.5) * h * 1.1
					c.draw_line(Vector2(lx, y + h + 3), Vector2(lx + step, y + h + 3 + h * 0.5), trim, 2.0, true)
					c.draw_line(Vector2(lx, y - 3), Vector2(lx - step, y - 3 - h * 0.5), trim, 2.0, true)
		"glitch":
			# Little cubes that flicker about (a new pattern a few times a second)
			var rng := RandomNumberGenerator.new()
			rng.seed = i * 7919 + int(_t * 6.0)
			var m := 3 if emblem else 2
			for k in m:
				var bs2 := s * rng.randf_range(0.3, 0.6)
				var off := Vector2(rng.randf_range(-s, s) * (0.4 if emblem else 1.0), rng.randf_range(-s * 1.2, 0.0) if not emblem else rng.randf_range(-s * 0.4, s * 0.2))
				c.draw_rect(Rect2(at + off - Vector2(bs2, bs2) * 0.5, Vector2(bs2, bs2)), col if k % 2 == 0 else trim)
		"chaos":
			# Cracks running through the frame, glowing
			var cl := s * (1.2 if emblem else 1.0)
			var pts := PackedVector2Array([at + Vector2(-cl * 0.3, -cl * 0.9 if not emblem else -cl * 0.5)])
			pts.append(at + Vector2(cl * 0.15, -cl * 0.4 if not emblem else -cl * 0.1))
			pts.append(at + Vector2(-cl * 0.1, 0.0 if not emblem else cl * 0.15))
			pts.append(at + Vector2(cl * 0.25, h * 0.6 if not emblem else cl * 0.5))
			var glow := 0.6 + 0.4 * sin(_t * 3.0 + i)
			c.draw_polyline(pts, Color(trim, glow), 3.0 if emblem else 2.0, true)
		"buzz":
			var hr := s * (0.7 if emblem else 0.5)
			var o := at + (Vector2.ZERO if emblem else Vector2(0, -hr * 0.9))
			var hex := PackedVector2Array()
			for k in 6:
				var a := TAU * k / 6.0 + PI / 6.0
				hex.append(o + Vector2(cos(a), sin(a)) * hr)
			c.draw_colored_polygon(hex, trim if i % 2 == 0 else col)
			if emblem:
				c.draw_circle(o, hr * 0.4, Color(1, 1, 1))
				c.draw_circle(o, hr * 0.18, Color(0.08, 0.05, 0.12))
		"music":
			var ns := s * (0.8 if emblem else 0.6)
			var bounce := 0.0 if emblem else absf(sin(_t * 4.0 + i * 0.8)) * ns * 0.5
			var o := at + Vector2(0, (ns * 0.4 if emblem else -ns * 0.4) - bounce)
			_oval(o, Vector2(ns * 0.38, ns * 0.28), trim)
			c.draw_line(o + Vector2(ns * 0.33, 0), o + Vector2(ns * 0.33, -ns * 1.2), trim, 3.0)
			c.draw_line(o + Vector2(ns * 0.33, -ns * 1.2), o + Vector2(ns * 0.75, -ns * 0.85), trim, 3.0)
		"hush":
			for k in 3:
				var a := 0.18 - k * 0.05
				var off := Vector2(sin(_t * 0.8 + i + k) * s * 0.4, -s * (0.3 + k * 0.5) if not emblem else -s * (k - 1) * 0.3)
				c.draw_circle(at + off, s * (0.55 - k * 0.1), Color(col.lightened(0.4), a * (3.0 if emblem else 1.5)))
		"gloam":
			var mr := s * (0.7 if emblem else 0.45)
			var o := at + (Vector2.ZERO if emblem else Vector2(0, -mr * 1.1))
			c.draw_circle(o, mr, col)
			c.draw_circle(o + Vector2(mr * 0.45, -mr * 0.2), mr * 0.85, Color(0.04, 0.02, 0.07) if emblem else col.darkened(0.82))
		_:
			# Stars
			var sr := s * (0.75 if emblem else 0.5)
			var o := at + (Vector2.ZERO if emblem else Vector2(0, -sr * 0.7))
			var star := PackedVector2Array()
			for k in 10:
				var a := TAU * k / 10.0 - PI / 2.0
				star.append(o + Vector2(cos(a), sin(a)) * (sr if k % 2 == 0 else sr * 0.45))
			c.draw_colored_polygon(star, trim)


func _oval(at: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 16:
		var a := TAU * k / 16.0
		pts.append(at + Vector2(cos(a) * r.x, sin(a) * r.y))
	_bar.draw_colored_polygon(pts, col)
