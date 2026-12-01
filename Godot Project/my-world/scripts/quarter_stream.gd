extends Node3D

# The clock quarters joined on to the Void with no door (Hayden, 30 Nov 2026: "is there any way to make it one seamless
# world with the cycles of time", then "Yes, go seamless", Midnight first, then 1 Dec "Then we can get started on the
# other areas"). Quarters puts one of these in the town for each quarter once the quarters are open. Each opens a gap
# in one of the town's unseen walls, and past it a pass winds out to its quarter, built in the same world as the town
# (scripts/quarter_level.gd with embedded on) rather than as a level of its own, so you just walk there and the sky
# turns to the quarter's hour on the way (Quarters sets Clock.sky_pull from how far out along the pass you are).
#   Midnight  north       the Moonpass        Dawn  east              the Daybreak Pass
#   Noon      south-east  the Sunway          Dusk  north-west        the Lantern Pass
#
# Only what's near is ever there, the way open-world games stream their regions (ideas from
# DigitallyTailored/Godot-Open-World-Database and etodd/godot-scattershot, both MIT, nothing copied): walking up to a
# pass, its quarter's models are read on a thread first (READ_AT), then it's built a piece a frame (BUILD_AT), and once
# you're well away again it's freed (FREE_AT), so the town costs what it always did. Until it's built a gate holds the
# gap shut, so nobody can walk out into nothing.

const LEVEL := preload("res://scripts/quarter_level.gd")
const CROSSING := preload("res://scripts/crossing.gd")

const READ_AT := 160.0                         # metres from the mouth: read the models ahead
const BUILD_AT := 110.0                        # build it
const FREE_AT := 220.0                         # free it again (further than BUILD_AT, so it never flickers)
const PEAK_CLEAR := 140.0                      # mountains standing in a quarter are hidden
const OUT := 100.0                             # a quarter's middle is this far out past its mouth
const GAP_HALF := 10.0                         # half the gap in the wall

# mouth: where the pass meets the town's wall (x, z); out: the way out of town through it
const STREAMS := {
	"midnight": {"mouth": Vector2(-20, -256), "out": Vector2(0, -1)},
	"dawn": {"mouth": Vector2(146, 34), "out": Vector2(1, 0)},
	"noon": {"mouth": Vector2(124, 106), "out": Vector2(0, 1)},
	"dusk": {"mouth": Vector2(-146, -222), "out": Vector2(-1, 0)},
}
const PASS_MODELS := [
	"res://models/props/boulder_canyon/canyon_wall.glb", "res://models/props/boulder_canyon/rock_pillar.glb",
	"res://models/props/boulder_canyon/arch_slab.glb", "res://models/props/skyreach/kerb_stone.glb",
	"res://models/props/void_town/request_board.glb", "res://models/props/skyreach/prayer_flag.glb",
]
const MODELS := {
	"midnight": [
		"res://models/props/dark_hollow/moon_lamp.glb", "res://models/props/dark_hollow/glow_mushrooms.glb",
		"res://models/props/race/observatory.glb", "res://models/props/stars_hollow/telescope.glb",
		"res://models/props/skyreach/waystone.glb", "res://models/props/dark_hollow/crooked_tree.glb",
		"res://models/props/shared/crystal.glb", "res://models/props/shard_isle/echo_stand.glb",
		"res://models/props/skyreach/star_bloom.glb", "res://models/props/skyreach/ring_rock.glb",
		"res://models/props/dark_hollow/hollow_log.glb", "res://models/props/boulder_canyon/canyon_boulder.glb",
		"res://models/props/shared/boulder.glb",
	],
	"dawn": [
		"res://models/props/lanternmoor/lantern_post.glb", "res://models/props/skyreach/star_bloom.glb",
		"res://models/props/glenmoor/croft.glb", "res://models/props/secret_garden/garden_bench.glb",
		"res://models/props/secret_garden/flower_stem.glb", "res://models/props/secret_garden/flower_head.glb",
		"res://models/props/secret_garden/rose_arch.glb", "res://models/props/glenmoor/standing_stone.glb",
		"res://models/props/shared/hay_bale.glb", "res://models/props/lanternmoor/lantern_tree.glb",
	],
	"noon": [
		"res://models/props/rhythm_springs/tiki_torch.glb", "res://models/props/skyreach/star_bloom.glb",
		"res://models/props/race/stand_void.glb", "res://models/props/star_arena/spotlight_tower.glb",
		"res://models/props/race/race_board.glb", "res://models/props/rhythm_springs/palm.glb",
		CROSSING.TOWER, CROSSING.BANNER,
	],
	"dusk": [
		"res://models/props/lanternmoor/lantern_post.glb", "res://models/props/dark_hollow/glow_mushrooms.glb",
		"res://models/props/lanternmoor/beacon.glb", "res://models/props/secret_garden/garden_bench.glb",
		"res://models/props/swamp/hut_lanternmoor.glb", "res://models/props/lanternmoor/lantern_tree.glb",
	],
}

var quarter := "midnight"                      # which quarter this one streams (set before it's added)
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
	name = node_name(quarter)
	add_to_group("quarter_stream")
	_split_wall.call_deferred()


static func node_name(id: String) -> String:
	return "Quarter Stream %s" % id.capitalize()


static func mouth_of(id: String) -> Vector2:
	return STREAMS[id].mouth


static func out_of(id: String) -> Vector2:
	return STREAMS[id].out


static func origin_of(id: String) -> Vector2:
	return mouth_of(id) + out_of(id) * OUT


static func origin_3d(id: String, y := 0.0) -> Vector3:
	var o := origin_of(id)
	return Vector3(o.x, y, o.y)


static func in_quarter(at: Vector3, id := "") -> bool:
	# Standing inside a quarter's ring (the pass's far end counts, its mouth doesn't); "" for any of them
	if id == "":
		return quarter_at(at) != ""
	return Vector2(at.x, at.z).distance_to(origin_of(id)) < LEVEL.WALL_R - 2.0


static func quarter_at(at: Vector3) -> String:
	for id in STREAMS:
		if in_quarter(at, id):
			return id
	return ""


static func along(at: Vector3, id: String) -> Vector2:
	# Where she is from the mouth: x how far out through it (negative still in town), y how far to the side
	var d := Vector2(at.x, at.z) - mouth_of(id)
	var o := out_of(id)
	return Vector2(d.dot(o), absf(d.dot(Vector2(-o.y, o.x))))


func is_built() -> bool:
	return level != null and bool(level.get("is_built"))


# -----------------------------------------------------------------------------
# The gap in the wall
# -----------------------------------------------------------------------------
func _split_wall() -> void:
	# The town's unseen walls are four plain boxes (tools/build_town.gd). The one this pass goes through is put away
	# and two shorter ones go either side of the gap, with the gate in it. North and south walls run along x, east and
	# west along z.
	var scene := get_parent()
	var bounds := scene.get_node_or_null("WorldBounds")
	var mouth := mouth_of(quarter)
	var o := out_of(quarter)
	var along_x := absf(o.y) > 0.5
	var holder := StaticBody3D.new()
	holder.name = "Pass Walls %s" % quarter.capitalize()
	scene.add_child(holder)
	var top := 25.0
	var lo := -150.0 if along_x else -260.0
	var hi := 150.0 if along_x else 110.0
	if bounds:
		for body in bounds.get_children():
			var b := body as StaticBody3D
			if b == null or b.get_child_count() == 0:
				continue
			var cs := b.get_child(0) as CollisionShape3D
			var box := cs.shape as BoxShape3D if cs else null
			if box == null or cs.disabled:
				continue
			var p := b.global_position
			if along_x and (box.size.x < 100.0 or absf(p.z - mouth.y) > 6.0):
				continue
			if not along_x and (box.size.z < 100.0 or absf(p.x - mouth.x) > 6.0):
				continue
			cs.disabled = true
			b.set_meta("quarter_stream_split", true)
			top = p.y
			lo = (p.x - box.size.x / 2.0) if along_x else (p.z - box.size.z / 2.0)
			hi = (p.x + box.size.x / 2.0) if along_x else (p.z + box.size.z / 2.0)
	var mid := mouth.x if along_x else mouth.y
	_wall_piece(holder, "Wall A", lo, mid - GAP_HALF, top, along_x)
	_wall_piece(holder, "Wall B", mid + GAP_HALF, hi, top, along_x)
	gate = _wall_piece(holder, "Pass Gate", mid - GAP_HALF, mid + GAP_HALF, top, along_x)
	gate.disabled = is_built()
	# The ground at the mouth, so the quarter's ground meets the town's without a lip
	var inside := mouth - o * 6.0
	var hit := _ground_at(Vector3(inside.x, 0, inside.y))
	origin_y = hit.y if hit != Vector3.INF else 0.0
	_wall_done = true


func _wall_piece(holder: StaticBody3D, n: String, a0: float, a1: float, y: float, along_x: bool) -> CollisionShape3D:
	var mouth := mouth_of(quarter)
	var cs := CollisionShape3D.new()
	cs.name = n
	var box := BoxShape3D.new()
	var length := absf(a1 - a0)
	box.size = Vector3(length, 60.0, 2.0) if along_x else Vector3(2.0, 60.0, length)
	cs.shape = box
	holder.add_child(cs)
	var m := (a0 + a1) / 2.0
	cs.global_position = Vector3(m, y, mouth.y) if along_x else Vector3(mouth.x, y, m)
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
	# in this quarter are marked as its own and hidden while it's there (only to look at: they have nothing solid)
	var holder := get_parent().find_child("Mountains", true, false) as Node3D
	if holder == null or not holder.has_meta("alien_mountains"):
		return
	var o := origin_of(quarter)
	for p in holder.get_children():
		var n := p as Node3D
		if n == null or not String(n.name).begins_with("Peak") or n.has_meta("quarter_hidden"):
			continue
		var at := n.global_position
		if Vector2(at.x, at.z).distance_to(o) < PEAK_CLEAR:
			n.set_meta("quarter_hidden", quarter)
			hidden_peaks += 1
	_peaks_done = true
	_show_peaks(level == null)


func _show_peaks(show: bool) -> void:
	var holder := get_parent().find_child("Mountains", true, false) as Node3D
	if holder == null:
		return
	for p in holder.get_children():
		if p is Node3D and str(p.get_meta("quarter_hidden", "")) == quarter:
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
	var d := Vector2(player.global_position.x, player.global_position.z).distance_to(mouth_of(quarter))
	if level == null:
		if d < READ_AT and not _read:
			_read = true
			Loading.read_soon(PASS_MODELS + MODELS[quarter])
		if d < BUILD_AT:
			build()
	elif d > FREE_AT:
		unload()
	if d > FREE_AT + 40.0:
		_read = false


func build() -> void:
	if level != null:
		return
	var o := out_of(quarter)
	var lv = LEVEL.new()
	lv.quarter_id = quarter
	lv.embedded = true
	lv.name = "%s Quarter" % quarter.capitalize()
	lv.position = origin_3d(quarter, origin_y)
	lv.rotation.y = atan2(-o.x, -o.y)          # its +Z (the pass) faces back in at the town
	lv.ground_index = STREAMS.keys().find(quarter)
	var others: Array[Vector2] = []
	for id in STREAMS:
		if id != quarter:
			others.append(origin_of(id))
	lv.keep_clear = others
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
