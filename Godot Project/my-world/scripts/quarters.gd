extends Node

# Autoload "Quarters": the clock quarters (Hayden, 30 Nov 2026: "making what we have built so far just 1/4 of the
# overarching map that includes 3 other rival factions competing to be the winner", then "its in the middle with 4
# around it"). The Void we've built is the Turning Quarter in the middle of a clock face, the only place where time
# still turns. Round it are four quarters, each stuck at one hour, each home to a faction of chosen kids who picked the
# hour that suits them (Hayden: "characters choose to stay in time zones based on personality"):
#   Midnight (north)  the Moonwatch      quiet stargazers who love secrets and puzzles
#   Dawn     (east)   the Daybreakers    cheery early risers who love fresh starts and helping
#   Noon     (south)  the Highsun Crew   loud, bright, sporty, love winning
#   Dusk     (west)   the Lanternlight   cosy storytellers who light lanterns as the sun sets
# Every name is a working name for Hayden to change (the plan: claude.ai/artifact/XV6kkaZd44f9odyMW4XtAE).
#
# Each quarter is a level of its own (scenes/quarters/<id>.tscn, built at load by scripts/quarter_level.gd), so only
# the place you're in is ever loaded: you go in through a Crossing, an arch in the faction's colours put into the Void
# at play time out at that side of the town (GATE), like the Arena Gate (scripts/arena.gd). Coming back out puts you
# in front of it. The crossings appear once The First Night's done (nothing's said about them before: no spoilers).
#
# Where you spend your time: every second in a quarter (and in the Turning Quarter) is counted, per save, and a
# faction warms to you the more time you spend in its quarter (warmth(): friendlier hellos and its board says how well
# it knows you). Nothing is ever locked or taken away for not visiting. Saved as "quarters" in the save. The finer
# where-you-walked picture for playtests is PlayMap's (scripts/play_map.gd), kept on this computer only.

signal changed

const TOWN := "res://scenes/town/town.tscn"
const ORDER := ["midnight", "dawn", "noon", "dusk"]
const TURNING := "turning"                        # the middle: the Void we've built
const STREAM := preload("res://scripts/quarter_stream.gd")
# Quarters you walk into from the Void with no door (scripts/quarter_stream.gd); the rest still have a Crossing
const SEAMLESS := ["midnight"]
# Walking north out of town the sky turns to Midnight: none of it at SKY_FROM, all of it at SKY_TO (z, metres)
const SKY_FROM := -226.0
const SKY_TO := -286.0

# gate: x, z of the Crossing in the Void (checked flat, dry, clear and off the paths by tools/test_quarters.gd);
# facing: the way its front looks, back in towards the town. The town's south edge is full (the Lily Pond, the Gaming
# Station, the soccer field and trees), so Noon's Crossing is round past the soccer field, to the south-east.
const QUARTERS := {
	"midnight": {"name": "the Midnight Quarter", "hour": "Midnight", "faction": "the Moonwatch", "leader": "Hush",
		"about": "We watch the stars and keep the best secrets.", "crest": "moon",
		"colour": Color(0.2, 0.24, 0.62), "trim": Color(0.82, 0.86, 1.0), "glow": Color(0.7, 0.8, 1.0),
		"gate": Vector2(-20, -238), "facing": Vector2(0, 1)},
	"dawn": {"name": "the Dawn Quarter", "hour": "Dawn", "faction": "the Daybreakers", "leader": "Aurora",
		"about": "Every day's a fresh start. Need a hand?", "crest": "sunrise",
		"colour": Color(0.98, 0.66, 0.42), "trim": Color(1.0, 0.85, 0.4), "glow": Color(1.0, 0.75, 0.45),
		"gate": Vector2(128, 25), "facing": Vector2(-1, 0)},
	"noon": {"name": "the Noon Quarter", "hour": "Noon", "faction": "the Highsun Crew", "leader": "Blaze",
		"about": "Biggest air, fastest laps. Think you can beat us?", "crest": "sun",
		"colour": Color(0.3, 0.62, 0.95), "trim": Color(1.0, 0.86, 0.2), "glow": Color(1.0, 0.92, 0.45),
		"gate": Vector2(120, 76), "facing": Vector2(-0.6, -0.8)},
	"dusk": {"name": "the Dusk Quarter", "hour": "Dusk", "faction": "the Lanternlight", "leader": "Ember",
		"about": "Pull up a seat. Every lantern has a story.", "crest": "lantern",
		"colour": Color(0.55, 0.26, 0.48), "trim": Color(1.0, 0.68, 0.3), "glow": Color(1.0, 0.65, 0.3),
		"gate": Vector2(-132, -77), "facing": Vector2(1, 0)},
}

# How well a faction knows you, by minutes spent in its quarter (warmth() is the index)
const WARMTH_MINUTES := [0.0, 2.0, 10.0, 30.0]
const WARMTH_NAMES := ["a new face", "friendly", "good friends", "best friends"]

var seconds := {}                                 # quarter id (or TURNING) -> seconds spent there, this save
var coming_out := ""                              # the quarter you're on your way back from ("" for none)
var counting := true                              # (tests switch the counting off)
var _was_here := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE     # paused: nothing counts
	get_tree().scene_changed.connect(_on_scene_changed)
	_on_scene_changed.call_deferred()


static func scene_of(id: String) -> String:
	return "res://scenes/quarters/%s.tscn" % id


func info(id: String) -> Dictionary:
	return QUARTERS.get(id, {})


func here() -> String:
	# The quarter you're in now: a quarter's id, TURNING in the Void, "" anywhere else
	var s := get_tree().current_scene
	if s == null:
		return ""
	if s.scene_file_path == TOWN:
		var p := get_tree().get_first_node_in_group("player") as Node3D
		if p and s.get_node_or_null("Quarter Stream") and STREAM.in_quarter(p.global_position):
			return "midnight"
		return TURNING
	for id in ORDER:
		if s.scene_file_path == scene_of(id):
			return id
	return ""


# -----------------------------------------------------------------------------
# Time spent, and warmth
# -----------------------------------------------------------------------------
func _process(delta: float) -> void:
	_pull_sky()
	if not counting or Loading.busy:
		return
	var id := here()
	if id != _was_here:
		# Walking in over the pass is the same as coming through a Crossing: they say hello
		if _was_here == TURNING and id in SEAMLESS:
			Game.message(hello(id))
		_was_here = id
	if id == "" or get_tree().get_first_node_in_group("player") == null:
		return
	seconds[id] = float(seconds.get(id, 0.0)) + delta


func _pull_sky() -> void:
	# In the Void, the further north you are the nearer the sky is to Midnight's (Clock.sky_hours()), so it darkens all
	# the way along the Moonpass and is midnight by the time you're in. Everywhere else the sky is left alone.
	var k := 0.0
	var s := get_tree().current_scene
	if s and s.scene_file_path == TOWN and s.get_node_or_null("Quarter Stream"):
		var p := get_tree().get_first_node_in_group("player") as Node3D
		if p:
			k = smoothstep(0.0, 1.0, clampf((SKY_FROM - p.global_position.z) / (SKY_FROM - SKY_TO), 0.0, 1.0))
	if absf(float(Clock.sky_pull.k) - k) > 0.0001:
		Clock.sky_pull = {"k": k, "to": 0.0}


func minutes_in(id: String) -> float:
	return float(seconds.get(id, 0.0)) / 60.0


func warmth(id: String) -> int:
	var m := minutes_in(id)
	var w := 0
	for k in WARMTH_MINUTES.size():
		if m >= WARMTH_MINUTES[k]:
			w = k
	return w


func warmth_text(id: String) -> String:
	var w := warmth(id)
	return "%s  %s" % ["★".repeat(w) + "☆".repeat(WARMTH_MINUTES.size() - 1 - w), WARMTH_NAMES[w]]


func hello(id: String) -> String:
	# What you hear coming in, warmer the more you've been (short: Hayden wants less reading)
	var q := info(id)
	var who := str(q.faction).capitalize()
	match warmth(id):
		0:
			return "%s. %s look up. Who's this?" % [str(q.name).capitalize(), who]
		1:
			return "%s wave hello!" % who
		2:
			return "%s cheer: \"You're back!\"" % who
		_:
			return "%s run to meet you!" % who


func favourite() -> String:
	# The quarter you've spent longest in (not counting the middle), "" before any
	var best := ""
	var most := 0.0
	for id in ORDER:
		if float(seconds.get(id, 0.0)) > most:
			most = float(seconds.get(id, 0.0))
			best = id
	return best


func save_data() -> Dictionary:
	var s := {}
	for k in seconds:
		s[str(k)] = snappedf(float(seconds[k]), 0.1)
	return {"seconds": s}


func load_data(data: Dictionary) -> void:
	reset()
	var s = data.get("seconds", {})
	if s is Dictionary:
		for k in s:
			if str(k) in ORDER or str(k) == TURNING:
				seconds[str(k)] = maxf(float(s[k]), 0.0)
	changed.emit()


func reset() -> void:
	seconds.clear()
	coming_out = ""
	changed.emit()


# -----------------------------------------------------------------------------
# The Crossings, in the Void
# -----------------------------------------------------------------------------
func open() -> bool:
	# Once The First Night's done (old saves from before it have it done), like the Star Arena
	return Quests.is_done("first_night") or not Quests.is_started("first_night") and Dialogue.flags.has("popped_gloop_king")


func _on_scene_changed() -> void:
	var scene := get_tree().current_scene as Node3D
	if scene == null or scene.scene_file_path != TOWN:
		return
	if open():
		for id in ORDER:
			if id in SEAMLESS:
				continue
			if scene.get_node_or_null("Crossing %s" % str(QUARTERS[id].hour)) == null:
				_place_crossing(scene, id)
		if scene.get_node_or_null("Quarter Stream") == null:
			scene.add_child(STREAM.new())
	if coming_out != "":
		var id := coming_out
		coming_out = ""
		_land_by.call_deferred(id)


func gate_out(id: String) -> Dictionary:
	# Where you come out, back from a quarter: just in front of its Crossing, facing the town
	var q := info(id)
	var g: Vector2 = q.gate
	var f: Vector2 = q.facing
	var at := g + f * 5.0
	return {"position": Vector3(at.x, 2.0, at.y), "yaw": atan2(f.x, f.y)}


func _land_by(id: String) -> void:
	await get_tree().physics_frame
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	var scene := get_tree().current_scene as Node3D
	if player == null or scene == null:
		return
	var at: Vector3 = gate_out(id).position
	player.global_position = Bosses.ground(scene, at.x, at.z) + Vector3(0, 1.0, 0)
	player.velocity = Vector3.ZERO


func enter(id: String) -> void:
	if not open() or not QUARTERS.has(id):
		return
	Game.pending_message = hello(id)
	Game.go(scene_of(id), "Entrance", str(info(id).name))


func leave(id: String) -> void:
	# From a quarter back to the Void, in front of its Crossing
	var out := gate_out(id)
	Game.pending_message = "Back in the Void. Time's turning again."
	coming_out = id
	Game.go_to_point(TOWN, out.position, float(out.yaw), "the Void")


func _place_crossing(scene: Node3D, id: String) -> void:
	var q := info(id)
	var g: Vector2 = q.gate
	var f: Vector2 = q.facing
	var c = (load("res://scripts/crossing.gd") as GDScript).new()
	c.name = "Crossing %s" % str(q.hour)
	c.quarter = id
	c.set("label", "%s Crossing" % str(q.hour))
	scene.add_child(c)
	c.global_position = Bosses.ground(scene, g.x, g.y)
	c.rotation.y = atan2(f.x, f.y)                # its +Z (front) looks back in at the town
	c.build(false)
