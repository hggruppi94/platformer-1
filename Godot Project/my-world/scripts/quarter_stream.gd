extends Node3D

# The Midnight Quarter joined on to the Void with no door (Hayden, 30 Nov 2026: "is there any way to make it one seamless
# world with the cycles of time", then "Yes, go seamless", Midnight first). Quarters puts one of these in the town once
# the quarters are open. It opens a gap in the town's unseen north wall, and past it the Moonpass winds out through the
# mountains into the Midnight Quarter, built in the same world as the town (scripts/quarter_level.gd with embedded on)
# rather than as a level of its own, so you just walk there and the sky turns to midnight on the way (Quarters sets
# Clock.sky_pull from how far north you are).
#
# Only what's near is ever there, the way open-world games stream their regions (ideas from
# DigitallyTailored/Godot-Open-World-Database and etodd/godot-scattershot, both MIT, nothing copied): heading north,
# the quarter's models are read on a thread first (READ_AT), then it's built a piece a frame (BUILD_AT), and once you're
# well away again it's freed (FREE_AT), so the town costs what it always did. Until it's built a gate holds the gap shut,
# so nobody can walk out into nothing.

const LEVEL := preload("res://scripts/quarter_level.gd")

const QUARTER := "midnight"
const ORIGIN := Vector2(-20, -356)             # the quarter's middle (x, z); its +Z faces the town
const MOUTH := Vector2(-20, -256)              # where the Moonpass meets the town's north wall
const GAP := Vector2(-30, -10)                 # the gap in the north wall, from x to x
const READ_AT := 160.0                         # metres from the mouth: read the models ahead
const BUILD_AT := 110.0                        # build it
const FREE_AT := 220.0                         # free it again (further than BUILD_AT, so it never flickers)
const PEAK_CLEAR := 140.0                      # mountains standing in the quarter are hidden
const MODELS := [
	"res://models/props/boulder_canyon/canyon_wall.glb", "res://models/props/boulder_canyon/rock_pillar.glb",
	"res://models/props/boulder_canyon/arch_slab.glb", "res://models/props/boulder_canyon/canyon_boulder.glb",
	"res://models/props/skyreach/kerb_stone.glb", "res://models/props/dark_hollow/moon_lamp.glb",
	"res://models/props/dark_hollow/glow_mushrooms.glb", "res://models/props/race/observatory.glb",
	"res://models/props/stars_hollow/telescope.glb", "res://models/props/skyreach/waystone.glb",
	"res://models/props/dark_hollow/crooked_tree.glb", "res://models/props/shared/crystal.glb",
	"res://models/props/shard_isle/echo_stand.glb", "res://models/props/skyreach/star_bloom.glb",
	"res://models/props/skyreach/ring_rock.glb", "res://models/props/dark_hollow/hollow_log.glb",
	"res://models/props/shared/boulder.glb", "res://models/props/skyreach/prayer_flag.glb",
	"res://models/props/void_town/request_board.glb",
]

var level: Node3D                              # the quarter, while it's there
var gate: CollisionShape3D                     # holds the gap shut until it's built
var origin_y := 0.0
var hidden_peaks := 0                          # (for tests)
var builds := 0                                # (for tests) how many times it's been built
var _read := false
var _wall_done := false
var _peaks_done := false
var _tick := 0.0


func _ready() -> void:
	name = "Quarter Stream"
	_split_wall.call_deferred()


static func origin_3d(y := 0.0) -> Vector3:
	return Vector3(ORIGIN.x, y, ORIGIN.y)


static func in_quarter(at: Vector3) -> bool:
	# Standing inside the Midnight Quarter's ring (the Moonpass's far end counts, its mouth doesn't)
	return Vector2(at.x, at.z).distance_to(ORIGIN) < LEVEL.WALL_R - 2.0


func is_built() -> bool:
	return level != null and bool(level.get("is_built"))


# -----------------------------------------------------------------------------
# The gap in the wall
# -----------------------------------------------------------------------------
func _split_wall() -> void:
	# The town's unseen walls are four plain boxes (tools/build_town.gd). The north one is put away and two shorter ones
	# go either side of the gap, with the gate in it.
	var scene := get_parent()
	var bounds := scene.get_node_or_null("WorldBounds")
	var holder := StaticBody3D.new()
	holder.name = "Pass Walls"
	scene.add_child(holder)
	var top := 25.0
	var west := -150.0
	var east := 150.0
	if bounds:
		for body in bounds.get_children():
			var b := body as StaticBody3D
			if b == null or b.get_child_count() == 0:
				continue
			var cs := b.get_child(0) as CollisionShape3D
			var box := cs.shape as BoxShape3D if cs else null
			if box == null or box.size.x < 100.0 or absf(b.global_position.z - MOUTH.y) > 6.0:
				continue
			cs.disabled = true
			b.set_meta("quarter_stream_split", true)
			top = b.global_position.y
			west = b.global_position.x - box.size.x / 2.0
			east = b.global_position.x + box.size.x / 2.0
	_wall_piece(holder, "Wall West", west, GAP.x, top)
	_wall_piece(holder, "Wall East", GAP.y, east, top)
	gate = _wall_piece(holder, "Pass Gate", GAP.x, GAP.y, top)
	gate.disabled = is_built()
	# The ground at the mouth, so the quarter's ground meets the town's without a lip
	var hit := _ground_at(Vector3(MOUTH.x, 0, MOUTH.y + 6.0))
	origin_y = hit.y if hit != Vector3.INF else 0.0
	_wall_done = true


func _wall_piece(holder: StaticBody3D, n: String, x0: float, x1: float, y: float) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.name = n
	var box := BoxShape3D.new()
	box.size = Vector3(absf(x1 - x0), 60.0, 2.0)
	cs.shape = box
	holder.add_child(cs)
	cs.global_position = Vector3((x0 + x1) / 2.0, y, MOUTH.y)
	return cs


func _ground_at(at: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 60, 0), at - Vector3(0, 60, 0))
	var r := space.intersect_ray(q)
	return r.position if r else Vector3.INF


# -----------------------------------------------------------------------------
# Mountains standing where the quarter is
# -----------------------------------------------------------------------------
func _hide_peaks() -> void:
	# The jagged mountains (scripts/alien_mountains.gd) are put in a moment after the town loads; the ones whose feet are
	# in the quarter are hidden (only to look at: they have nothing solid). They come back if the quarter's freed.
	var holder := get_parent().find_child("Mountains", true, false) as Node3D
	if holder == null or not holder.has_meta("alien_mountains"):
		return
	for p in holder.get_children():
		var n := p as Node3D
		if n == null or not String(n.name).begins_with("Peak"):
			continue
		var at := n.global_position
		if Vector2(at.x, at.z).distance_to(ORIGIN) < PEAK_CLEAR:
			n.set_meta("quarter_hidden", true)
			hidden_peaks += 1
	_peaks_done = true
	_show_peaks(level == null)


func _show_peaks(show: bool) -> void:
	var holder := get_parent().find_child("Mountains", true, false) as Node3D
	if holder == null:
		return
	for p in holder.get_children():
		if p is Node3D and p.has_meta("quarter_hidden"):
			(p as Node3D).visible = show


# -----------------------------------------------------------------------------
# Streaming it in and out
# -----------------------------------------------------------------------------
func _process(delta: float) -> void:
	if not _peaks_done:
		_hide_peaks()
	_tick -= delta
	if _tick > 0.0 or not _wall_done:
		return
	_tick = 0.2
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var d := Vector2(player.global_position.x, player.global_position.z).distance_to(MOUTH)
	if level == null:
		if d < READ_AT and not _read:
			_read = true
			Loading.read_soon(MODELS)
		if d < BUILD_AT:
			build()
	elif d > FREE_AT:
		unload()
	if d > FREE_AT + 40.0:
		_read = false


func build() -> void:
	if level != null:
		return
	var lv = LEVEL.new()
	lv.quarter_id = QUARTER
	lv.embedded = true
	lv.name = "Midnight Quarter"
	lv.position = origin_3d(origin_y)
	lv.built.connect(_on_built)
	get_parent().add_child(lv)
	level = lv
	builds += 1
	_show_peaks(false)


func _on_built() -> void:
	if gate:
		gate.disabled = true


func unload() -> void:
	if level == null:
		return
	if gate:
		gate.disabled = false
	level.queue_free()
	level = null
	_show_peaks(true)
