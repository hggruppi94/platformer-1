extends Node3D

# One of the four clock quarters round the Void (scripts/quarters.gd, the "Quarters" autoload). A level of its own
# (scenes/quarters/<id>.tscn, made by tools/build_quarters.gd: only this script, an Entrance and the player), so only
# the quarter you're in is loaded. Everything else is built here when it loads, like the Star Arena.
#
# Every quarter is stuck at its hour: the sky, the sun and the lamps never move on (Dawn's sun is always just up,
# Midnight's always the middle of the night), under a dream sky of its own (scripts/world_sky.gd "q_<id>"). Each has
# the same shape: you come in through the Crossing on the town side (+Z), a path runs in to the faction's base in the
# middle, the Faction Board stands beside the path, and the faction's own places sit round it:
#   Midnight  the Moonwatch's Tower (an observatory on a hill), the Falling Star Fields (a ring of waystones round
#             crystals), moon lamps and telescopes
#   Dawn      the Daybreakers' Sunrise Hall (a whitewashed hall), the Dew Meadows (giant flowers, rose arches),
#             standing stones catching the first light
#   Noon      the Highsun Stadium (stands round a sports field, spotlight towers, a start arch), palms
#   Dusk      the Lanternlight's Lantern Village (huts in a crescent, lantern trees and posts) round the Story Circle
#             (benches round a beacon)
# Every model is one we've already baked (models/props/...), and the few plain surfaces (the ground, the path, the
# stage) wear the baked tiling patches (detail_props.gd dress_place), so nothing new goes in unbaked.
#
# The faction leaders and their questlines come next, once they've been designed (Hayden's character recipe needs
# their pictures first). For now the Faction Board says who they are and how well they know you (Quarters.warmth()).

const WORLD_SKY := preload("res://scripts/world_sky.gd")
const CROSSING := preload("res://scripts/crossing.gd")
const USE_SPOT := preload("res://scripts/use_spot.gd")
const DETAIL := preload("res://scripts/detail_props.gd")
const QUARTER_LAND := preload("res://scripts/quarter_land.gd")

const WALL_R := 100.0                          # an unseen wall round the quarter
const IN_Z := 84.0                             # the Crossing back to the Void (+Z, the town side)
const BOARD_AT := Vector3(5.5, 0, 58.0)        # the Faction Board, beside the path

# Each hour's light: sky top, horizon, ground's far colour, the sun's colour, energy, pitch and turn (degrees), and
# how much light comes from the sky
const HOURS := {
	"midnight": {"top": Color(0.02, 0.03, 0.1), "horizon": Color(0.1, 0.12, 0.3), "ground": Color(0.04, 0.05, 0.1),
		"sun": Color(0.6, 0.7, 1.0), "energy": 0.4, "pitch": -50.0, "yaw": 150.0, "ambient": 0.6,
		"fog": Color(0.1, 0.12, 0.28), "grass": Color(0.16, 0.2, 0.32), "path": Color(0.42, 0.44, 0.58)},
	"dawn": {"top": Color(0.45, 0.55, 0.9), "horizon": Color(1.0, 0.72, 0.55), "ground": Color(0.4, 0.32, 0.3),
		"sun": Color(1.0, 0.78, 0.55), "energy": 0.95, "pitch": -12.0, "yaw": -90.0, "ambient": 0.65,
		"fog": Color(1.0, 0.8, 0.7), "fog_density": 0.002, "grass": Color(0.55, 0.72, 0.38), "path": Color(0.86, 0.76, 0.62)},
	"noon": {"top": Color(0.2, 0.45, 0.95), "horizon": Color(0.72, 0.87, 1.0), "ground": Color(0.35, 0.4, 0.35),
		"sun": Color(1.0, 0.98, 0.92), "energy": 1.25, "pitch": -75.0, "yaw": 20.0, "ambient": 0.55,
		"fog": Color(0.75, 0.88, 1.0), "fog_density": 0.0012, "grass": Color(0.3, 0.68, 0.25), "path": Color(0.76, 0.58, 0.4)},
	"dusk": {"top": Color(0.22, 0.14, 0.4), "horizon": Color(1.0, 0.52, 0.32), "ground": Color(0.25, 0.15, 0.2),
		"sun": Color(1.0, 0.6, 0.35), "energy": 0.7, "pitch": -8.0, "yaw": 90.0, "ambient": 0.55,
		"fog": Color(0.7, 0.42, 0.45), "grass": Color(0.4, 0.42, 0.3), "path": Color(0.7, 0.55, 0.5)},
}

@export var quarter_id := ""
# Midnight lies round the Void now, one seamless world (scripts/quarter_stream.gd): it's built as a part of the town
# when you walk up to its pass, with no sky, sun or Crossing of its own (the town's sky turns to midnight as you go
# through: Clock.sky_pull), open on its town side, and a piece at a time so the walk never stutters.
var embedded := false
var is_built := false
var keep_clear: Array[Vector2] = []           # (embedded) the other quarters' middles, in the world: no hills there
var ground_index := 0                          # (embedded) which quarter, so the far grounds sit at different depths
signal built

var placed := {}                               # (for tests) what kind -> how many models went in
var board_label: Label3D
var _env: Environment
var _sun: DirectionalLight3D
var _rng := RandomNumberGenerator.new()
var _refresh := 0.0


func _enter_tree() -> void:
	# You come in just inside the Crossing, facing in to the base (north, -Z)
	for n in [get_node_or_null("Entrance"), get_node_or_null("Player")]:
		if n is Node3D:
			(n as Node3D).position = Vector3(0, 1.0, IN_Z - 6.0)
			(n as Node3D).rotation.y = 0.0


func _ready() -> void:
	_rng.seed = hash(quarter_id)
	if embedded:
		_build_streamed()
		return
	_environment()
	_ground()
	_crossing()
	_board()
	match quarter_id:
		"midnight":
			_midnight()
		"dawn":
			_dawn()
		"noon":
			_noon()
		"dusk":
			_dusk()
	_details()
	_dress()
	WORLD_SKY.place(self, "q_" + quarter_id)
	is_built = true


func _build_streamed() -> void:
	# One piece a frame, the way ScatterShot (etodd/godot-scattershot, MIT) makes its chunks: a frame that builds the
	# whole quarter at once would hitch right as you walk through the pass
	for step in [_ground, _board, _place_quarter, _details, _dress]:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		step.call()
	is_built = true
	built.emit()


func _place_quarter() -> void:
	match quarter_id:
		"midnight":
			_midnight()
		"dawn":
			_dawn()
		"noon":
			_noon()
		"dusk":
			_dusk()


func info() -> Dictionary:
	return Quarters.info(quarter_id)


func hour() -> Dictionary:
	return HOURS[quarter_id]


func ground_y() -> float:
	return 0.0


func land_y(x: float, z: float) -> float:
	# The height of the quarter's land at a spot (0 on a flat quarter, and on the flat places of one with a landform:
	# scripts/quarter_land.gd)
	return QUARTER_LAND.at(quarter_id, x, z)


# -----------------------------------------------------------------------------
# Little helpers
# -----------------------------------------------------------------------------
func _mat(n: String, c: Color, rough := 0.85, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = n
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _box(parent: Node3D, n: String, size: Vector3, at: Vector3, m: Material, solid := true, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.rotation.y = yaw
	parent.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		body.name = n + " Body"
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		body.add_child(cs)
		mi.add_child(body)
	return mi


static func bounds_of(n: Node3D) -> AABB:
	# A model's box in its own space (every mesh under it, as it stands)
	var box := AABB()
	var first := true
	var inv := n.global_transform.affine_inverse() if n.is_inside_tree() else Transform3D()
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var t := (inv * mi.global_transform) if n.is_inside_tree() else _local_to(n, mi)
		var b := t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _local_to(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D()
	var at: Node = n
	while at != null and at != root:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


func prop(path: String, kind: String, at: Vector3, yaw := 0.0, height := 0.0, solid := true, tint := Color(0, 0, 0, 0)) -> Node3D:
	# One of our baked models, standing on the ground at `at`, turned `yaw`, made `height` tall (0: as built). Solid
	# ones get a box of their size. A tint colours models baked pale to be tinted (flags, flower heads).
	# Embedded, a model's read through the detail pipeline's keep (read ahead by Loading.read_soon() as you come up
	# to the pass, so it's ready and never read twice)
	var ps := (DETAIL._scene(path) if embedded else load(path)) as PackedScene
	if ps == null:
		return null
	var holder := Node3D.new()
	holder.name = kind.capitalize()
	add_child(holder)
	holder.position = at + Vector3(0, land_y(at.x, at.z), 0)
	holder.rotation.y = yaw
	var m := ps.instantiate() as Node3D
	m.name = "Model"
	holder.add_child(m)
	var b := bounds_of(m)
	if height > 0.0 and b.size.y > 0.01:
		m.scale = Vector3.ONE * (height / b.size.y)
		b = bounds_of(m)
	m.position.y -= b.position.y * 1.0 - 0.0
	if tint.a > 0.0:
		_tint(m, tint)
	if solid:
		var nb := bounds_of(m)
		nb.position += m.position * 0.0
		var body := StaticBody3D.new()
		body.name = "Body"
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var size := nb.size * Vector3(0.85, 1.0, 0.85)
		bs.size = Vector3(maxf(size.x, 0.3), maxf(size.y, 0.3), maxf(size.z, 0.3))
		cs.shape = bs
		cs.position = nb.get_center() + Vector3(0, m.position.y, 0)
		body.add_child(cs)
		holder.add_child(body)
	placed[kind] = int(placed.get(kind, 0)) + 1
	return holder


static func _tint(n: Node, c: Color) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var src := (mi as MeshInstance3D).get_active_material(s) as StandardMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as StandardMaterial3D
			m.albedo_color = src.albedo_color * c
			if m.emission_enabled:
				m.emission = c
			(mi as MeshInstance3D).set_surface_override_material(s, m)


func ring(path: String, kind: String, centre: Vector3, r: float, count: int, height: float, solid := true,
		tint := Color(0, 0, 0, 0), from := 0.0, to := TAU, face_in := true) -> void:
	for k in count:
		var a := from + (to - from) * (k + 0.5) / count
		var at := centre + Vector3(sin(a) * r, 0, cos(a) * r)
		prop(path, kind, at, a + (PI if face_in else 0.0), height, solid, tint)


func scatter(path: String, kind: String, centre: Vector3, r_min: float, r_max: float, count: int, h_min: float,
		h_max: float, solid := false, tint := Color(0, 0, 0, 0), keep_clear := []) -> void:
	var n := 0
	var tries := 0
	while n < count and tries < count * 20:
		tries += 1
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(r_min * r_min, r_max * r_max))
		var at := centre + Vector3(sin(a) * r, 0, cos(a) * r)
		var ok := absf(at.x) > 5.0 or at.z < 4.0          # off the path in
		if embedded and absf(at.x) < 11.0 and at.z > MOONPASS_FROM - 2.0:
			ok = false                                     # out of the pass's gorge
		if land_y(at.x, at.z) < -0.4:
			ok = false                                     # not down in a hollow of the land (Midnight's frozen tarn)
		for c in keep_clear:
			if Vector2(at.x, at.z).distance_to(Vector2(c.x, c.z)) < c.y:
				ok = false
		if not ok:
			continue
		prop(path, kind, at, _rng.randf() * TAU, _rng.randf_range(h_min, h_max), solid, tint)
		n += 1


func _label(parent: Node3D, text: String, at: Vector3, size := 48, yaw := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.outline_size = 12
	l.modulate = Color(1, 0.97, 0.9)
	l.outline_modulate = Color(0.1, 0.06, 0.15)
	l.position = at
	l.rotation.y = yaw
	parent.add_child(l)
	return l


func _lamp(at: Vector3, c: Color, energy := 2.0, reach := 9.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = reach
	l.position = at + Vector3(0, land_y(at.x, at.z), 0)
	add_child(l)
	return l


# -----------------------------------------------------------------------------
# What every quarter has
# -----------------------------------------------------------------------------
func _environment() -> void:
	var h := hour()
	_env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = h.top
	sm.sky_horizon_color = h.horizon
	sm.ground_horizon_color = h.horizon.darkened(0.3)
	sm.ground_bottom_color = h.ground
	sky.sky_material = sm
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = h.ambient
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 0.8 if quarter_id in ["midnight", "dusk"] else 0.5
	_env.fog_enabled = true
	_env.fog_light_color = h.fog
	_env.fog_density = h.get("fog_density", 0.004)
	_env.fog_sky_affect = 0.15
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun" if quarter_id != "midnight" else "Moon"
	_sun.light_color = h.sun
	_sun.light_energy = h.energy
	_sun.shadow_enabled = true
	_sun.rotation = Vector3(deg_to_rad(h.pitch), deg_to_rad(h.yaw), 0)
	add_child(_sun)


func _ground() -> void:
	var h := hour()
	var g := Node3D.new()
	g.name = "Ground"
	add_child(g)
	# Embedded, the ground stops where the Void's begins (just past the town's wall) and the path runs on out to it
	var near_edge := WALL_R + 4.0 if embedded else 160.0
	if QUARTER_LAND.has_land(quarter_id):
		# A landform of its own (scripts/quarter_land.gd), out to just past the wall, with the far ground lower under
		# the skyline's hills (a different depth for each quarter, so two grounds side by side never flicker)
		QUARTER_LAND.build(g, quarter_id, h.grass)
		var far := 160.0 + WALL_R - 8.0 if embedded else 320.0
		_box(g, "Quarter Far Ground", Vector3(320, 1.0, far),
			Vector3(0, -2.0 - ground_index * 0.15, (WALL_R - 8.0 - 160.0) / 2.0 if embedded else 0.0),
			_mat("Quarter Grass", h.grass, 0.95), false)
	elif embedded:
		# A round floor out to just past the wall, and far ground under the hills a little lower, a different depth
		# for each quarter: two quarters side by side overlap out there, and two grounds at one height would flicker
		var disc := MeshInstance3D.new()
		disc.name = "Quarter Ground"
		var cm := CylinderMesh.new()
		cm.top_radius = WALL_R + 5.0
		cm.bottom_radius = WALL_R + 5.0
		cm.height = 3.0
		cm.radial_segments = 64
		disc.mesh = cm
		disc.material_override = _mat("Quarter Grass", h.grass, 0.95)
		disc.position.y = -1.5
		g.add_child(disc)
		var body := StaticBody3D.new()
		body.name = "Quarter Floor"
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = WALL_R + 5.0
		cyl.height = 3.0
		cs.shape = cyl
		cs.position.y = -1.5
		body.add_child(cs)
		g.add_child(body)
		_box(g, "Quarter Far Ground", Vector3(320, 1.0, 160.0 + WALL_R - 8.0),
			Vector3(0, -2.0 - ground_index * 0.15, (WALL_R - 8.0 - 160.0) / 2.0), _mat("Quarter Grass", h.grass, 0.95), false)
	else:
		_box(g, "Quarter Ground", Vector3(320, 1.0, 160.0 + near_edge), Vector3(0, -0.5, (near_edge - 160.0) / 2.0),
			_mat("Quarter Grass", h.grass, 0.95))
	# The path in from the Crossing (or the pass) to the base
	var path_end := near_edge if embedded else IN_Z
	_box(g, "Quarter Path", Vector3(6.0, 0.06, path_end - 8.0), Vector3(0, 0.03, (path_end + 8.0) / 2.0),
		_mat("Quarter Path", h.path, 0.9), false)
	# Low hills all round past the wall, so the quarter has a skyline (never reached)
	var hill_m := _mat("Quarter Hills", h.grass.darkened(0.25), 1.0)
	for k in 22:
		var a := TAU * k / 22.0 + _rng.randf_range(-0.1, 0.1)
		var r := _rng.randf_range(125.0, 150.0)
		if embedded and cos(a) > 0.5:
			continue                               # (that side's the Void now)
		if embedded and _near_neighbour(Vector3(sin(a) * r, 0, cos(a) * r), 46.0):
			continue                               # (that's another quarter's ground)
		var hill := MeshInstance3D.new()
		hill.name = "Hill"
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 24
		sm.rings = 12
		hill.mesh = sm
		hill.material_override = hill_m
		var w := _rng.randf_range(28.0, 46.0)
		hill.scale = Vector3(w, _rng.randf_range(10.0, 24.0), w * 0.8)
		hill.position = Vector3(sin(a) * r, -2.0, cos(a) * r)
		hill.rotation.y = a
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(hill)
	# The unseen wall round it
	var walls := StaticBody3D.new()
	walls.name = "Quarter Wall"
	g.add_child(walls)
	var n := 36
	for k in n:
		if embedded and k == 0:
			continue                               # the gap to the pass (scripts/quarter_stream.gd)
		var a := TAU * k / n
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.0 * PI * WALL_R / n + 1.0, 40.0, 2.0)
		cs.shape = bs
		cs.position = Vector3(sin(a) * WALL_R, 15.0, cos(a) * WALL_R)
		cs.rotation.y = a
		walls.add_child(cs)


func _near_neighbour(local: Vector3, room: float) -> bool:
	# Is this spot (in the quarter's own space) within reach of another quarter's ground?
	var w := global_transform * local if is_inside_tree() else local
	for o in keep_clear:
		if Vector2(w.x, w.z).distance_to(o) < WALL_R + 5.0 + room:
			return true
	return false


func _crossing() -> void:
	var c = CROSSING.new()
	c.name = "Crossing Home"
	c.quarter = quarter_id
	c.set("label", "To the Void")
	add_child(c)
	c.position = Vector3(0, 0, IN_Z)
	c.rotation.y = PI                          # its front (+Z) looks in, towards the base
	c.build(true)


func _board() -> void:
	# The Faction Board: who they are, and how well each faction knows you. Its words are on the face looking at the
	# path (-X), the crest over it.
	var b := prop("res://models/props/void_town/request_board.glb", "board", BOARD_AT, -PI / 2.0 + 0.3, 3.2, true)
	var q := info()
	var yaw := -PI / 2.0 + 0.3
	var face := Vector3(sin(yaw), 0, cos(yaw))
	board_label = _label(self, "", BOARD_AT + Vector3(0, 2.2, 0) + face * 0.2, 22, yaw)
	board_label.name = "Faction Board Text"
	board_label.pixel_size = 0.005
	board_label.outline_size = 8
	board_label.double_sided = false
	board_label.width = 520
	board_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var crest := CROSSING.crest_model(str(q.crest), q.glow)
	crest.scale = Vector3.ONE * 0.45
	crest.position = BOARD_AT + Vector3(0, 4.4, 0)
	crest.rotation.y = yaw
	add_child(crest)
	var spot := USE_SPOT.make(BOARD_AT + face * 1.6, func() -> String: return "read the Faction Board",
		_read_board, 2.4, 2.4)
	spot.name = "Board Spot"
	add_child(spot)
	# What another faction's first quest wants from this hour waits beside the board (scripts/factions.gd)
	var gift_at := BOARD_AT + face * 1.6 + Vector3(0, 0, -3.5)
	Factions.dress_quarter(self, quarter_id, gift_at + Vector3(0, land_y(gift_at.x, gift_at.z), 0))
	_refresh_board()
	if b:
		b.name = "Faction Board"


func board_text() -> String:
	var q := info()
	var lines: Array[String] = [str(q.faction).to_upper(), str(q.about), "Leader: %s" % str(q.leader), "",
		"WHO KNOWS YOU BEST"]
	var ids: Array = Quarters.ORDER.duplicate()
	ids.sort_custom(func(a, b2) -> bool: return Quarters.minutes_in(a) > Quarters.minutes_in(b2))
	for id in ids:
		lines.append("%s  %s" % [str(Quarters.info(id).faction).capitalize(), Quarters.warmth_text(id)])
	return "\n".join(lines)


func _refresh_board() -> void:
	if board_label:
		board_label.text = board_text()


func _read_board() -> void:
	var q := info()
	Game.message("%s: you're %s." % [str(q.faction).capitalize(), Quarters.WARMTH_NAMES[Quarters.warmth(quarter_id)]])


func _process(delta: float) -> void:
	_refresh += delta
	if _refresh >= 5.0:
		_refresh = 0.0
		_refresh_board()


# -----------------------------------------------------------------------------
# Detail, in layers (the idea from ProtonScatter, HungryProton/scatter, MIT: big anchors first, then smaller things
# clustered round them, so it reads as places rather than an even sprinkle)
# -----------------------------------------------------------------------------
const MOONPASS_FROM := 72.0                    # the Moonpass gorge runs from here out to the town (local +Z)
var anchors: Array[Vector3] = []               # (for tests) the outcrops the small things cluster round
var fireflies: MultiMeshInstance3D


func _details() -> void:
	if embedded:
		_pass()
	if quarter_id != "midnight":
		return
	_outcrops()
	_stargazing_ring()
	_fireflies(Vector3(0, 0, 10), 70.0, 110)


func _clear_of_places(p: Vector3, room := 0.0) -> bool:
	# Off the path, the tower hill, the star field, the echo stands and the board
	if absf(p.x) < 10.0 + room and p.z > -30.0:
		return false
	for c in [Vector3(0, 0, -12), Vector3(48, 0, -26), Vector3(-40, 0, -20), Vector3(-38, 0, 30), BOARD_AT]:
		if Vector2(p.x - c.x, p.z - c.z).length() < 22.0 + room:
			return false
	return Vector2(p.x, p.z).length() < WALL_R - 8.0


# Each quarter's way in from the Void: its name, the rock's tint, its lamps and the little things in the corners
const PASSES := {
	"midnight": {"name": "THE MOONPASS", "rock": Color(0.42, 0.48, 0.78),
		"lamp": "res://models/props/dark_hollow/moon_lamp.glb", "lamp_h": 3.4,
		"bits": "res://models/props/dark_hollow/glow_mushrooms.glb", "bits_tint": Color(0.6, 0.75, 1.0), "bits_h": [0.5, 0.9]},
	"dawn": {"name": "THE DAYBREAK PASS", "rock": Color(1.0, 0.8, 0.66),
		"lamp": "res://models/props/lanternmoor/lantern_post.glb", "lamp_h": 3.6,
		"bits": "res://models/props/skyreach/star_bloom.glb", "bits_tint": Color(1.0, 0.75, 0.8), "bits_h": [0.5, 0.8]},
	"noon": {"name": "THE SUNWAY", "rock": Color(1.0, 0.9, 0.7),
		"lamp": "res://models/props/rhythm_springs/tiki_torch.glb", "lamp_h": 2.6,
		"bits": "res://models/props/skyreach/star_bloom.glb", "bits_tint": Color(1.0, 0.95, 0.5), "bits_h": [0.5, 0.8]},
	"dusk": {"name": "THE LANTERN PASS", "rock": Color(0.75, 0.52, 0.56),
		"lamp": "res://models/props/lanternmoor/lantern_post.glb", "lamp_h": 3.6,
		"bits": "res://models/props/dark_hollow/glow_mushrooms.glb", "bits_tint": Color(1.0, 0.7, 0.4), "bits_h": [0.5, 0.9]},
}


func _pass() -> void:
	# The way in from the Void: a gorge of rock in the quarter's colours that bends round a spur, so its base only
	# shows once you're round the bend, with an arch of rock over its mouth. Walls stand either side of the path's
	# line and the spur pushes the walk over to one side and back.
	var style: Dictionary = PASSES[quarter_id]
	var rock: Color = style.rock
	var z := WALL_R + 2.0
	while z > MOONPASS_FROM:
		var bend := sin((z - MOONPASS_FROM) / (WALL_R - MOONPASS_FROM) * PI) * 2.0   # the gorge sways round the spur
		for side in [-1.0, 1.0]:
			var x: float = side * (7.5 + _rng.randf_range(0.0, 1.5)) + bend
			prop("res://models/props/boulder_canyon/canyon_wall.glb", "pass wall", Vector3(x, 0, z),
				_rng.randf_range(-0.08, 0.08), _rng.randf_range(11.0, 16.0), true, rock)
		z -= 4.0
	# The spur in the middle of the bend: a pillar you walk round (the path's wide enough either side)
	prop("res://models/props/boulder_canyon/rock_pillar.glb", "pass spur", Vector3(-1.5, 0, 86.0), 0.4, 7.0, true, rock)
	# The arch over the mouth, and its name
	var arch := prop("res://models/props/boulder_canyon/arch_slab.glb", "pass arch", Vector3(0, 9.0, 96.0), 0.0, 0.0,
		false, rock)
	if arch:
		var b := bounds_of(arch.get_node("Model"))
		if b.size.x > 0.01:
			arch.scale = Vector3.ONE * (20.0 / b.size.x)
	var name_l := _label(self, str(style.name), Vector3(0, 8.0, 99.0), 64)
	name_l.modulate = info().trim
	# Kerb stones along the walk through, and lamps so it's never too dark to see the way
	for zz in range(int(WALL_R), int(MOONPASS_FROM) - 1, -6):
		var bend2 := sin((float(zz) - MOONPASS_FROM) / (WALL_R - MOONPASS_FROM) * PI) * 3.0
		for side in [-1.0, 1.0]:
			prop("res://models/props/skyreach/kerb_stone.glb", "kerb stone", Vector3(side * 3.6 + bend2 * 0.3, 0, zz),
				_rng.randf_range(-0.2, 0.2), 0.5, false, rock)
	for zz in [94.0, 80.0]:
		prop(str(style.lamp), "pass lamp", Vector3(-5.0, 0, zz), PI / 2.0, float(style.lamp_h), true)
		_lamp(Vector3(-5.0, float(style.lamp_h), zz), info().glow, 1.8, 10.0)
	# Little things in the gorge's corners
	var hs: Array = style.bits_h
	for n in 10:
		var zz := _rng.randf_range(MOONPASS_FROM + 2.0, WALL_R)
		var side := -1.0 if n % 2 == 0 else 1.0
		prop(str(style.bits), "pass bits", Vector3(side * 5.6, 0, zz), _rng.randf() * TAU,
			_rng.randf_range(float(hs[0]), float(hs[1])), false, style.bits_tint)


func _outcrops() -> void:
	# Big rocks first, spread out like blue noise (each at least 20 m from the last), then a cluster round each:
	# glowing mushrooms in its lee, star blooms and little crystals at its foot, a smaller boulder leaning on it
	var night := Color(0.45, 0.5, 0.8)
	var tries := 0
	while anchors.size() < 8 and tries < 400:
		tries += 1
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(20.0 * 20.0, 86.0 * 86.0))
		var p := Vector3(sin(a) * r, 0, cos(a) * r)
		if p.z > MOONPASS_FROM - 6.0 or not _clear_of_places(p, 2.0):
			continue
		var far := true
		for q in anchors:
			if q.distance_to(p) < 20.0:
				far = false
		if not far:
			continue
		anchors.append(p)
	for p in anchors:
		prop("res://models/props/boulder_canyon/canyon_boulder.glb", "outcrop", p, _rng.randf() * TAU,
			_rng.randf_range(3.5, 6.0), true, night)
		if _rng.randf() < 0.4:
			prop("res://models/props/boulder_canyon/rock_pillar.glb", "rock pillar", p + _off(3.0, 4.5),
				_rng.randf() * TAU, _rng.randf_range(5.0, 9.0), true, night)
		prop("res://models/props/shared/boulder.glb", "boulder", p + _off(3.0, 5.0), _rng.randf() * TAU,
			_rng.randf_range(1.2, 2.2), true, night)
		for n in 3:
			prop("res://models/props/dark_hollow/glow_mushrooms.glb", "glow mushrooms", p + _off(3.0, 6.5),
				_rng.randf() * TAU, _rng.randf_range(0.5, 1.0), false, Color(0.6, 0.75, 1.0))
		for n in 4:
			prop("res://models/props/skyreach/star_bloom.glb", "star bloom", p + _off(2.5, 7.0), _rng.randf() * TAU,
				_rng.randf_range(0.4, 0.7), false, Color(0.75, 0.85, 1.0))
		for n in 2:
			prop("res://models/props/shared/crystal.glb", "crystal", p + _off(2.5, 5.0), _rng.randf() * TAU,
				_rng.randf_range(0.6, 1.4), false, Color(0.7, 0.8, 1.0))
		_lamp(p + Vector3(0, 2.0, 0), Color(0.55, 0.7, 1.0), 0.8, 7.0)


func _off(r_min: float, r_max: float) -> Vector3:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(r_min, r_max)
	return Vector3(sin(a) * r, 0, cos(a) * r)


func _stargazing_ring() -> void:
	# The Moonwatch's stargazing spot: a ring of standing rocks with a log to lie back on, west of the path
	var at := Vector3(-38, 0, 30)
	ring("res://models/props/skyreach/ring_rock.glb", "ring rock", at, 7.0, 9, 2.0, true, Color(0.55, 0.6, 0.9))
	prop("res://models/props/dark_hollow/hollow_log.glb", "stargazing log", at, 0.6, 1.1, true)
	_label(self, "STARGAZERS' RING", at + Vector3(0, 4.5, 0), 48)
	_lamp(at + Vector3(0, 1.5, 0), info().glow, 1.2, 9.0)


func _fireflies(centre: Vector3, r: float, count: int) -> void:
	# One MultiMesh of glowing dots that drift and bob (all the moving is in the shader, so they cost nothing to run)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	mm.mesh = q
	mm.instance_count = count
	for k in count:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * r
		mm.set_instance_transform(k, Transform3D(Basis(), centre + Vector3(sin(a) * d, _rng.randf_range(0.6, 3.5), cos(a) * d)))
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 glow : source_color = vec4(0.65, 0.85, 1.0, 1.0);
varying float blink;
void vertex() {
	float id = float(INSTANCE_ID);
	vec3 drift = vec3(sin(TIME * 0.4 + id * 1.7), sin(TIME * 0.9 + id * 2.3) * 0.5, cos(TIME * 0.35 + id * 0.9)) * 0.8;
	vec3 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz + drift;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 p = world + right * VERTEX.x + up * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	blink = 0.5 + 0.5 * sin(TIME * 2.0 + id * 3.1);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, d);
	ALBEDO = glow.rgb * 3.0 * blink;
	ALPHA = a * blink;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	fireflies = MultiMeshInstance3D.new()
	fireflies.name = "Fireflies"
	fireflies.multimesh = mm
	fireflies.material_override = m
	fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireflies.extra_cull_margin = 4.0
	add_child(fireflies)
	placed["fireflies"] = count


func _dress() -> void:
	# The plain surfaces wear baked tiling patches (in world space, so they join up)
	DETAIL.dress_place(self, [["Quarter Path", "stone", 1.0], ["Quarter Stage", "floorboards", 1.0],
		["Quarter Hall Floor", "stone", 1.0], ["Mesa Arch", "rock", 1.0]])


# -----------------------------------------------------------------------------
# The quarters
# -----------------------------------------------------------------------------
func _flags(centre: Vector3, r: float, count: int) -> void:
	# The faction's flags (Skyreach's prayer flag, baked pale to be tinted) in its two colours
	var q := info()
	for k in count:
		var a := TAU * k / count
		prop("res://models/props/skyreach/prayer_flag.glb", "flag", centre + Vector3(sin(a) * r, 0, cos(a) * r), a,
			4.5, false, q.colour if k % 2 == 0 else q.trim)


func _crest_on_high(at: Vector3, size := 1.0) -> void:
	var q := info()
	var c := CROSSING.crest_model(str(q.crest), q.glow)
	c.name = "Faction Crest"
	c.position = at
	c.scale = Vector3.ONE * size
	add_child(c)
	_lamp(at, q.glow, 2.5, 14.0)


func _midnight() -> void:
	# The Moonwatch: their Tower (the observatory, big, on a low hill), the Falling Star Fields east of it (a ring of
	# waystones round glowing crystals), moon lamps along the path and telescopes on the hill
	var q := info()
	var hill := _box(self, "Tower Hill", Vector3(34, 2.0, 34), Vector3(0, 1.0, -12), _mat("Quarter Path", hour().path, 0.9))
	hill.name = "Tower Hill"
	prop("res://models/props/race/observatory.glb", "moonwatch tower", Vector3(0, 2.0, -16), 0.0, 16.0, true)
	_crest_on_high(Vector3(0, 21.0, -10), 1.2)
	for x in [-8.0, 8.0]:
		prop("res://models/props/stars_hollow/telescope.glb", "telescope", Vector3(x, 2.0, -2.0), PI + x * 0.05, 2.2, true)
	# Steps up the hill
	for k in 3:
		_box(self, "Hill Step", Vector3(6, 0.66, 1.2), Vector3(0, 0.33 * (k + 1) * 2.0 - 0.33, 5.5 - k * 1.1),
			_mat("Quarter Path", hour().path, 0.9))
	var field := Vector3(48, 0, -26)
	ring("res://models/props/skyreach/waystone.glb", "waystone", field, 16.0, 8, 4.2, true)
	scatter("res://models/props/shared/crystal.glb", "star crystal", field, 2.0, 13.0, 18, 1.0, 2.6, false,
		Color(0.7, 0.8, 1.0))
	_label(self, "THE FALLING STAR FIELDS", field + Vector3(0, 6.5, 0), 56)
	_lamp(field + Vector3(0, 3, 0), q.glow, 3.0, 22.0)
	for k in 6:
		var z := 70.0 - k * 11.0
		prop("res://models/props/dark_hollow/moon_lamp.glb", "moon lamp", Vector3(-4.5 if k % 2 == 0 else 4.5, 0, z),
			0.0, 3.4, true)
		_lamp(Vector3(-4.5 if k % 2 == 0 else 4.5, 3.4, z), q.glow, 1.6, 8.0)
	scatter("res://models/props/shard_isle/echo_stand.glb", "echo stand", Vector3(-40, 0, -20), 4.0, 14.0, 5, 1.6,
		2.2, true)
	scatter("res://models/props/dark_hollow/crooked_tree.glb", "night tree", Vector3.ZERO, 30.0, 92.0, 26, 7.0,
		12.0, true, Color(0, 0, 0, 0), [Vector3(48, -26, 24), Vector3(0, -12, 22), Vector3(0, 60, 10)])
	scatter("res://models/props/dark_hollow/glow_mushrooms.glb", "glow mushrooms", Vector3.ZERO, 14.0, 90.0, 24,
		0.6, 1.2, false, Color(0.6, 0.75, 1.0))
	_flags(Vector3(0, 2.0, -12), 15.5, 10)


func _dawn() -> void:
	# The Daybreakers: Sunrise Hall (Glenmoor's croft, big) with a rising-sun crest, the Dew Meadows (giant flowers
	# and rose arches) east of it, standing stones catching the first light, benches and hay
	var q := info()
	prop("res://models/props/glenmoor/croft.glb", "sunrise hall", Vector3(0, 0, -16), 0.0, 11.0, true)
	_crest_on_high(Vector3(0, 15.0, -9.0), 1.3)
	_box(self, "Hall Yard", Vector3(26, 0.08, 14), Vector3(0, 0.04, 0), _mat("Quarter Hall Floor", hour().path, 0.9), false)
	for x in [-7.0, 7.0]:
		prop("res://models/props/secret_garden/garden_bench.glb", "bench", Vector3(x, 0, 3.0), PI, 1.1, true)
	var meadow := Vector3(44, 0, -18)
	for k in 14:
		var a := TAU * k / 14.0 + _rng.randf_range(-0.2, 0.2)
		var r := _rng.randf_range(4.0, 15.0)
		var at := meadow + Vector3(sin(a) * r, 0, cos(a) * r)
		var h := _rng.randf_range(3.0, 5.5)
		var colours := [Color(1.0, 0.72, 0.5), Color(1.0, 0.9, 0.55), Color(1.0, 0.65, 0.75), Color(1, 1, 0.95)]
		prop("res://models/props/secret_garden/flower_stem.glb", "flower stem", at, 0.0, h, false, Color(0.6, 0.85, 0.45))
		prop("res://models/props/secret_garden/flower_head.glb", "flower head", at + Vector3(0, h - 0.3, 0),
			_rng.randf() * TAU, 1.0, false, colours[k % colours.size()])
	_label(self, "THE DEW MEADOWS", meadow + Vector3(0, 7.5, 0), 56)
	for k in 4:
		prop("res://models/props/secret_garden/rose_arch.glb", "rose arch", Vector3(0, 0, 48.0 - k * 9.0), 0.0, 3.4, false)
	ring("res://models/props/glenmoor/standing_stone.glb", "standing stone", Vector3(-42, 0, -14), 12.0, 9, 3.6, true)
	_label(self, "THE FIRST-LIGHT STONES", Vector3(-42, 6.0, -14), 48)
	scatter("res://models/props/shared/hay_bale.glb", "hay bale", Vector3(0, 0, 10), 14.0, 34.0, 10, 1.0, 1.3, true)
	scatter("res://models/props/lanternmoor/lantern_tree.glb", "dawn tree", Vector3.ZERO, 34.0, 92.0, 22, 6.0,
		10.0, true, Color(0, 0, 0, 0), [Vector3(44, -18, 22), Vector3(-42, -14, 18), Vector3(0, 60, 10)])
	_flags(Vector3(0, 0, -6), 15.0, 10)
	_lamp(Vector3(0, 4.0, -6), q.glow, 1.5, 14.0)


func _noon() -> void:
	# The Highsun Crew: the Highsun Stadium (stands round a sports field, four spotlight towers), a start arch on the
	# way in and palms round the edge, all under the high sun
	var q := info()
	var field := Vector3(0, 0, -18)
	_box(self, "Highsun Field", Vector3(44, 0.08, 30), field + Vector3(0, 0.04, 0), _mat("Highsun Turf", hour().grass.lightened(0.15), 0.95), false)
	_box(self, "Field Line", Vector3(0.3, 0.1, 30), field + Vector3(0, 0.06, 0), _mat("Line Paint", Color(1, 1, 1), 0.8), false)
	for side in [-1.0, 1.0]:
		for k in 3:
			prop("res://models/props/race/stand_void.glb", "stand", field + Vector3(side * 28.0, 0, -10.0 + k * 10.0),
				-side * PI / 2.0, 6.5, true)
	for k in 3:
		prop("res://models/props/race/stand_void.glb", "stand", field + Vector3(-12.0 + k * 12.0, 0, -21.0), 0.0, 6.5, true)
	for corner in [Vector3(-24, 0, -17), Vector3(24, 0, -17), Vector3(-24, 0, 17), Vector3(24, 0, 17)]:
		prop("res://models/props/star_arena/spotlight_tower.glb", "spotlight tower", field + corner, 0.0, 12.0, true)
	_crest_on_high(field + Vector3(0, 16.0, -21.0), 1.5)
	_label(self, "THE HIGHSUN STADIUM", field + Vector3(0, 12.5, -21.0), 72)
	_start_arch(Vector3(0, 0, 30))
	prop("res://models/props/race/race_board.glb", "race board", Vector3(-9, 0, 36), PI / 2.0 + 0.3, 3.0, true)
	scatter("res://models/props/rhythm_springs/palm.glb", "palm", Vector3.ZERO, 38.0, 92.0, 22, 8.0, 12.0, true,
		Color(0, 0, 0, 0), [Vector3(0, 60, 10)])
	scatter("res://models/props/rhythm_springs/tiki_torch.glb", "torch", Vector3(0, 0, 40), 8.0, 20.0, 8, 2.2, 2.6, true)
	_flags(field, 30.0, 14)
	_lamp(field + Vector3(0, 8, 0), q.glow, 0.8, 30.0)


func _start_arch(at: Vector3) -> void:
	# The race start arch's towers and banner (baked: tools/build_prop_void_gate.py), across the path in
	var arch := Node3D.new()
	arch.name = "Start Arch"
	arch.position = at
	add_child(arch)
	for side in [-1.0, 1.0]:
		var t := (load(CROSSING.TOWER) as PackedScene).instantiate() as Node3D
		t.position.x = side * 4.6
		arch.add_child(t)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.4, 7.0, 1.4)
		cs.shape = bs
		cs.position = Vector3(side * 4.6, 3.5, 0)
		body.add_child(cs)
		arch.add_child(body)
	var banner := (load(CROSSING.BANNER) as PackedScene).instantiate() as Node3D
	banner.scale.x = 4.6 / CROSSING.BANNER_HALF
	arch.add_child(banner)
	var l := _label(arch, "HIGHSUN", Vector3(0, 6.55, 0.45), 72)
	l.double_sided = false
	l.modulate = info().trim
	placed["start arch"] = 1


func _dusk() -> void:
	# The Lanternlight: the Lantern Village (huts in a crescent round the Story Circle, a beacon in its middle with
	# benches round it and a little stage), lantern posts along the path and lantern trees all round
	var q := info()
	var circle := Vector3(0, 0, -8)
	prop("res://models/props/lanternmoor/beacon.glb", "story beacon", circle, 0.0, 5.0, true)
	_lamp(circle + Vector3(0, 4.5, 0), q.glow, 4.0, 18.0)
	ring("res://models/props/secret_garden/garden_bench.glb", "bench", circle, 7.0, 8, 1.1, true, Color(0, 0, 0, 0),
		0.0, TAU, false)
	_label(self, "THE STORY CIRCLE", circle + Vector3(0, 7.0, 0), 56)
	_box(self, "Story Stage", Vector3(8, 0.5, 4), circle + Vector3(0, 0.25, -12.0), _mat("Quarter Stage", Color(0.55, 0.36, 0.28), 0.8))
	ring("res://models/props/swamp/hut_lanternmoor.glb", "lantern hut", circle, 26.0, 7, 7.0, true,
		Color(0, 0, 0, 0), PI * 0.55, PI * 1.45, true)
	_crest_on_high(circle + Vector3(0, 12.0, -14.0), 1.3)
	for k in 7:
		var z := 72.0 - k * 9.0
		var x := -4.2 if k % 2 == 0 else 4.2
		prop("res://models/props/lanternmoor/lantern_post.glb", "lantern post", Vector3(x, 0, z), PI / 2.0 if x < 0 else -PI / 2.0, 3.6, true)
		_lamp(Vector3(x, 3.2, z), q.glow, 1.6, 8.0)
	scatter("res://models/props/lanternmoor/lantern_tree.glb", "lantern tree", Vector3.ZERO, 34.0, 92.0, 26, 6.5,
		11.0, true, Color(0, 0, 0, 0), [Vector3(0, 60, 10)])
	scatter("res://models/props/dark_hollow/glow_mushrooms.glb", "glow mushrooms", Vector3.ZERO, 16.0, 90.0, 18,
		0.6, 1.1, false, Color(1.0, 0.7, 0.4))
	_flags(circle, 12.5, 8)
