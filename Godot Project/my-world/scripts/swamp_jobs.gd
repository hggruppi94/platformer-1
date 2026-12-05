extends Node3D

# The three jobs that wake a swamp's boss (Hayden, 5 Dec 2026: "a series of events such as flipping switches but the
# switch flipping should be a different event like putting out a fire, blowing a horn etc"). Each is a different
# thing to do, on its own island (the layout's "jobs": [kind, island]):
#   fire  a fire's caught (the Old Mire Hut's stilts; a dead stump in the Poison Mire). Put it out: pop 3 bubbles at
#         it, or come dripping from the swamp (waded in the last WET_FOR seconds) and splash it.
#   horn  a great old horn on a post: blow it (Interact), and its call rolls out over the swamp.
#   bell  the Moth Bell hanging in a frame: ring it with a bubble, a kick or a stomp on it, or by hand.
#   cage  a wisp shut in a cage of roots: tug the 3 roots loose (Interact, or a bubble each) and it flies free.
# Done ones stay done (Dialogue flags swamp_<kind>_job_<kind>). With all three done, the boss on the Mire Edge rises
# (scripts/swamp_boss.gd). Everything here is Godot shapes, ready for the graphic update.

const USE_SPOT := preload("res://scripts/use_spot.gd")
const WET_FOR := 12.0

var sw: Node3D                           # scripts/swamp.gd
var jobs: Array[Node3D] = []
var done := 0                            # (tests read these)
var _hinted := {}


func _lay() -> Dictionary:
	return sw.get("lay")


func flag(kind: String) -> String:
	return "swamp_%s_job_%s" % [str(sw.get("kind")), kind]


func is_done(kind: String) -> bool:
	return Dialogue.flags.has(flag(kind))


func _ready() -> void:
	for j in (_lay().get("jobs", []) as Array):
		var kind := str(j[0])
		var isl: Dictionary = (sw.get("islands") as Array)[int(j[1])]
		var c: Vector3 = sw.get("centre")
		var out := ((isl.at as Vector3) - c)
		out.y = 0.0
		out = out.normalized()
		var side := Vector3(out.z, 0, -out.x)
		var at: Vector3 = (isl.at as Vector3) + (out * (float(isl.r) - 1.4) if kind == "fire" and int(_lay().hut) == int(j[1])
			else side * float(isl.r) * 0.5)
		var n := Node3D.new()
		n.name = "Job " + kind.capitalize()
		n.position = at
		n.rotation.y = atan2(c.x - at.x, c.z - at.z)
		n.set_meta("kind", kind)
		add_child(n)
		jobs.append(n)
		call("_build_" + kind, n)
		if is_done(kind):
			done += 1
			call("_show_done_" + kind, n, true)


func all_done() -> bool:
	return done >= jobs.size() and jobs.size() > 0


func _finish(n: Node3D) -> void:
	var kind := str(n.get_meta("kind"))
	if is_done(kind):
		return
	Dialogue.set_flag(flag(kind))
	done += 1
	call("_show_done_" + kind, n, false)
	Juice.blip("sparkle", 1.0, -4.0)
	if all_done():
		Game.message("Something huge stirs by the way out...")
		sw.call("wake_boss")
	else:
		Game.message("%d of %d done. The swamp's waking up..." % [done, jobs.size()])


func _process(_delta: float) -> void:
	# A nudge, once, by a fire you can't put out yet
	var p := sw.get("player") as Node3D
	if p == null:
		return
	for n in jobs:
		if str(n.get_meta("kind")) == "fire" and not is_done("fire") and not _hinted.has(n) \
				and p.global_position.distance_to(n.global_position) < 4.0 and not _wet():
			_hinted[n] = true
			Game.message("Too hot! Pop bubbles at it, or get wet first.")


func _wet() -> bool:
	return float(sw.get("since_wet")) < WET_FOR


func _mat(n: String, c: Color, emit := 0.0) -> StandardMaterial3D:
	return sw.call("_mat", n, c, 0.8, emit)


func _put(mesh: Mesh, m: Material, at: Vector3, parent: Node3D, rot := Vector3.ZERO) -> MeshInstance3D:
	return sw.call("_mesh", mesh, m, at, parent, rot)


func _target(n: Node3D, h: float, r: float, on_hit: Callable) -> void:
	# Something bubbles and kicks can hit (scripts/shot_target.gd style: anything with shot())
	var body := StaticBody3D.new()
	body.name = "Hit"
	body.set_script(load("res://scripts/swamp_job_hit.gd"))
	body.set("on_hit", on_hit)
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = r
	cs.shape = sp
	body.add_child(cs)
	body.position.y = h
	n.add_child(body)


# fire -------------------------------------------------------------------------------------------------------------
func _build_fire(n: Node3D) -> void:
	var wood := _mat("Burnt Wood", Color(0.16, 0.11, 0.1))
	_put(sw.call("_cyl", 0.45, 0.6, 0.9, 10), wood, Vector3(0, 0.45, 0), n).name = "Stump"
	var flames := Node3D.new()
	flames.name = "Flames"
	n.add_child(flames)
	for i in 4:
		var col := Color(1.0, 0.55, 0.15).lerp(Color(1.0, 0.9, 0.4), i / 4.0)
		var f := _put(sw.call("_cyl", 0.0, 0.32 - i * 0.05, 0.9 - i * 0.1, 8), _mat("Flame %d" % i, col, 2.5),
			Vector3(cos(i * 1.7) * 0.15, 1.3, sin(i * 1.7) * 0.15), flames)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.name = "Glow"
	l.light_color = Color(1.0, 0.6, 0.25)
	l.light_energy = 1.6
	l.omni_range = 7.0
	l.position.y = 1.6
	flames.add_child(l)
	n.set_meta("hp", 3)
	_target(n, 1.1, 0.8, func() -> void: _douse(n, 1))
	var spot := USE_SPOT.make(Vector3(0, 0.2, 0), func() -> String:
			return "splash it out" if _wet() and not is_done("fire") else "",
		func() -> void: _douse(n, 3), 2.4, 2.4)
	spot.name = "Spot"
	n.add_child(spot)


func _douse(n: Node3D, k: int) -> void:
	if is_done("fire"):
		return
	n.set_meta("hp", int(n.get_meta("hp")) - k)
	Fx.burst(self, n.global_position + Vector3(0, 1.3, 0), Color(0.8, 0.9, 1.0, 0.8), 12, 0.1, 2.5, 1.0, 0.7)
	Juice.blip("squish", 1.2, -4.0)
	var flames := n.get_node("Flames") as Node3D
	flames.scale = Vector3.ONE * clampf(float(n.get_meta("hp")) / 3.0, 0.2, 1.0)
	if int(n.get_meta("hp")) <= 0:
		_finish(n)


func _show_done_fire(n: Node3D, quiet: bool) -> void:
	var flames := n.get_node("Flames") as Node3D
	flames.visible = false
	if not quiet:
		Fx.burst(self, n.global_position + Vector3(0, 1.2, 0), Color(0.6, 0.6, 0.65, 0.7), 24, 0.18, 2.0, 2.0, 1.4)
		Audio.play_at("splash", n.global_position, -2.0)


func _process_fire(n: Node3D) -> void:
	pass


# horn -------------------------------------------------------------------------------------------------------------
func _build_horn(n: Node3D) -> void:
	var wood := _mat("Horn Post", (_lay().bark as Color).lightened(0.2))
	var horn := _mat("Old Horn", Color(0.85, 0.78, 0.6))
	_put(sw.call("_cyl", 0.1, 0.13, 1.6, 8), wood, Vector3(0, 0.8, 0), n)
	var h := Node3D.new()
	h.name = "Horn"
	h.position = Vector3(0, 1.65, 0)
	n.add_child(h)
	_put(sw.call("_cyl", 0.08, 0.5, 1.6, 14), horn, Vector3(0, 0.1, -0.6), h, Vector3(-PI / 2.0 + 0.25, 0, 0))
	_put(sw.call("_cyl", 0.07, 0.09, 0.5, 8), horn, Vector3(0, -0.05, 0.4), h, Vector3(PI / 2.0 - 0.3, 0, 0))
	var spot := USE_SPOT.make(Vector3(0, 0.2, 0.9), func() -> String: return "blow the horn" if not is_done("horn") else "",
		func() -> void: _blow(n), 2.2, 2.4)
	spot.name = "Spot"
	n.add_child(spot)


func _blow(n: Node3D) -> void:
	Juice.blip("wail", 0.4, 0.0)
	var h := n.get_node("Horn") as Node3D
	var tw := create_tween()
	tw.tween_property(h, "scale", Vector3(1.15, 1.15, 1.15), 0.15)
	tw.tween_property(h, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC)
	for i in 3:
		get_tree().create_timer(0.25 * i).timeout.connect(func() -> void:
			if is_inside_tree():
				Fx.ripple(self, n.global_position + Vector3(0, 0.1, 0), Color(0.9, 0.95, 1.0, 0.6)))
	_finish(n)


func _show_done_horn(_n: Node3D, _quiet: bool) -> void:
	pass


# bell -------------------------------------------------------------------------------------------------------------
func _build_bell(n: Node3D) -> void:
	var wood := _mat("Bell Frame", (_lay().bark as Color).lightened(0.2))
	var brass := _mat("Moth Bell", Color(0.85, 0.75, 0.45), 0.2)
	for x: float in [-0.8, 0.8]:
		_put(sw.call("_cyl", 0.08, 0.1, 2.4, 8), wood, Vector3(x, 1.2, 0), n)
	_put(sw.call("_box", Vector3(1.9, 0.14, 0.18)), wood, Vector3(0, 2.4, 0), n)
	var b := Node3D.new()
	b.name = "Bell"
	b.position = Vector3(0, 2.35, 0)
	n.add_child(b)
	_put(sw.call("_cyl", 0.18, 0.5, 0.75, 16), brass, Vector3(0, -0.4, 0), b)
	_target(b, -0.45, 0.55, func() -> void: _ring(n))
	var spot := USE_SPOT.make(Vector3(0, 0.2, 0.9), func() -> String: return "ring the bell" if not is_done("bell") else "",
		func() -> void: _ring(n), 2.2, 2.4)
	spot.name = "Spot"
	n.add_child(spot)


func _ring(n: Node3D) -> void:
	var b := n.get_node("Bell") as Node3D
	var tw := create_tween()
	tw.tween_property(b, "rotation:x", 0.5, 0.12)
	tw.tween_property(b, "rotation:x", -0.35, 0.25)
	tw.tween_property(b, "rotation:x", 0.0, 0.5).set_trans(Tween.TRANS_ELASTIC)
	Juice.blip("clink", 0.55, -2.0)
	Fx.burst(self, b.global_position + Vector3(0, -0.4, 0), Color(1.0, 0.9, 0.55), 10, 0.06, 2.5, 0.0, 0.5)
	_finish(n)


func _show_done_bell(_n: Node3D, _quiet: bool) -> void:
	pass


# cage -------------------------------------------------------------------------------------------------------------
func _build_cage(n: Node3D) -> void:
	var root := _mat("Cage Root", (_lay().bark as Color).lightened(0.1))
	var glow := _mat("Caged Wisp", (_lay().motes as Color), 3.0)
	var w := _put(sw.call("_ball", 0.25, 10), glow, Vector3(0, 0.9, 0), n)
	w.name = "Wisp"
	for i in 3:
		var r := Node3D.new()
		r.name = "Root%d" % i
		r.rotation.y = TAU * i / 3.0
		n.add_child(r)
		_put(sw.call("_cyl", 0.06, 0.13, 2.2, 6), root, Vector3(0.55, 0.9, 0), r, Vector3(0, 0, 0.35))
		_put(sw.call("_cyl", 0.05, 0.1, 2.2, 6), root, Vector3(-0.3, 0.9, 0.45), r, Vector3(-0.3, 0, -0.3))
	n.set_meta("roots", 3)
	_target(n, 0.9, 0.7, func() -> void: _tug(n))
	var spot := USE_SPOT.make(Vector3(0, 0.2, 0), func() -> String: return "tug a root loose" if not is_done("cage") else "",
		func() -> void: _tug(n), 2.2, 2.4)
	spot.name = "Spot"
	n.add_child(spot)


func _tug(n: Node3D) -> void:
	if is_done("cage"):
		return
	var left := int(n.get_meta("roots")) - 1
	n.set_meta("roots", left)
	var r := n.get_node_or_null("Root%d" % left) as Node3D
	if r:
		var tw := create_tween()
		tw.tween_property(r, "position:y", -2.5, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(r.queue_free)
	Juice.blip("bonk", 0.8, -4.0)
	if left <= 0:
		_finish(n)


func _show_done_cage(n: Node3D, quiet: bool) -> void:
	for i in 3:
		var r := n.get_node_or_null("Root%d" % i)
		if r and quiet:
			r.queue_free()
	var w := n.get_node("Wisp") as Node3D
	if quiet:
		w.visible = false
		return
	var tw := create_tween()
	tw.tween_property(w, "position", Vector3(0, 8.0, 0), 2.0).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: w.visible = false)
	Game.message.call_deferred("The wisp's free! It twinkles a thank-you.")
