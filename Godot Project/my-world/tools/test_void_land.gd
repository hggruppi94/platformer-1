extends SceneTree

# Checks the Void's own landforms (scripts/void_land.gd, 2 Dec 2026): the land past the town's walls rises into each
# quarter's country but stays low where the quarters, their passes and the Gloop Kingdom's view are, never comes
# inside the walls, and has no collision; the rock towers and crags inside the walls stand on the ground, are solid,
# and keep clear of the townsfolk's paths, the race lines, trees, portals, lairs and anything else put in the town
# (pickups, crates, hidden places...); the floating islands float well over everything; and switched off, nothing's
# added.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_void_land.gd
#
# Your own save and settings are put aside (under their own names) and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.void_land_test_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.void_land_test_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"
const VOID_LAND := preload("res://scripts/void_land.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(400.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	root.get_node("Clock").set("pulls_home", false)

	# --- The shape, without loading anything ---
	for p in [Vector2(0, -75), Vector2(-140, 100), Vector2(140, -250), Vector2(-72, 49)]:
		check(is_equal_approx(VOID_LAND.height(p.x, p.y), VOID_LAND.BASE), "no rise inside the walls at %s" % p)
	var tall := {}
	# Each side rises somewhere along it (the quarters' rings keep stretches of it flat)
	var bands := {"east": [Vector2(190, -260), Vector2(190, 110)], "south": [Vector2(-150, 150), Vector2(150, 150)],
		"west": [Vector2(-190, -260), Vector2(-190, 110)], "north": [Vector2(-150, -300), Vector2(150, -300)]}
	for side in bands:
		var h := -INF
		for k in 41:
			var sp: Vector2 = bands[side][0].lerp(bands[side][1], k / 40.0)
			h = maxf(h, VOID_LAND.height(sp.x, sp.y))
		tall[side] = h
		check(h > 8.0, "the land rises on the %s side (%.1f m)" % [side, h])
	for id in VOID_LAND.QUARTERS:
		var q: Dictionary = VOID_LAND.QUARTERS[id]
		var c: Vector2 = q.centre
		check(VOID_LAND.height(c.x, c.y) < VOID_LAND.BASE + 0.5, "%s's ring stays clear (%.1f m)" % [id, VOID_LAND.height(c.x, c.y)])
		var worst := -INF
		for k in 11:
			var p: Vector2 = q.mouth.lerp(c, k / 10.0)
			worst = maxf(worst, VOID_LAND.height(p.x, p.y))
		check(worst < VOID_LAND.BASE + 0.5, "%s's pass stays clear (%.1f m)" % [id, worst])
	check(VOID_LAND.height(VOID_LAND.KINGDOM.x, VOID_LAND.KINGDOM.y) < VOID_LAND.BASE + 0.5, "the Gloop Kingdom's view stays clear")
	check(VOID_LAND.height(-190, -3) < VOID_LAND.BASE + 0.5, "the road from the Gloop Gate to the kingdom stays clear")

	# --- Off: nothing added ---
	VOID_LAND.enabled = false
	change_scene_to_file(TOWN)
	await _frames(10)
	check(current_scene.get_node_or_null("Void Land") == null, "switched off, the Void has no landforms")
	VOID_LAND.enabled = true

	# --- In the Void ---
	change_scene_to_file(TOWN)
	await _frames(10)
	await _physics(6)
	var town := current_scene as Node3D
	var land := town.get_node_or_null("Void Land") as Node3D
	check(land != null, "the Void has its landforms")
	if land == null:
		_finish()
		return
	print("built in %d ms" % VOID_LAND.last_ms)
	check(VOID_LAND.dress(town) == land, "dressing again changes nothing")
	var rim := land.find_child("Void Rim Land", true, false) as MeshInstance3D
	check(rim != null and land.get_meta("rim_triangles", 0) > 1000, "the rim's land is there (%d triangles)" % land.get_meta("rim_triangles", 0))
	check(land.find_children("*", "CollisionShape3D", true, false).filter(func(c): return not (c as Node).get_parent().get_parent().name == "Landforms").is_empty(),
		"nothing past the walls is solid")
	if rim:
		var inside := 0
		var verts: PackedVector3Array = rim.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if rim.mesh.get_surface_count() > 0 else PackedVector3Array()
		var arrays := rim.mesh.surface_get_arrays(0)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			var mid := (verts[idx[i]] + verts[idx[i + 1]] + verts[idx[i + 2]]) / 3.0
			if VOID_LAND.outside(mid.x, mid.z) <= 0.0:
				inside += 1
		check(inside == 0, "none of the rim's land is inside the walls (%d)" % inside)

	# The landforms inside the walls
	var forms := land.get_node("Landforms").get_children()
	check(forms.size() == VOID_LAND.INNER.size(), "%d landforms inside the walls" % forms.size())
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://routines/places.json"))
	var trees := town.find_child("Trees", true, false) as Node3D
	var races := root.get_node("Races")
	var bosses := root.get_node("Bosses")
	var spots := {"the Gloop Gate": bosses.GATE, "the Goblin Clockyard": bosses.CLOCKYARD,
		"Boulder Hollow": bosses.HOLLOW, "the Skyreach cleft": bosses.SKYREACH, "the Star Arena gate": root.get_node("Arena").GATE}
	for w in root.get_node("Portals").WORLDS:
		spots[str(w.id) + "'s portal"] = w.at
	var space := town.get_world_3d().direct_space_state
	for f in forms:
		var n := f as StaticBody3D
		var at := Vector2(n.global_position.x, n.global_position.z)
		var reach: float = n.get_meta("reach")
		var tag := "%s at (%.0f, %.0f)" % [n.name, at.x, at.y]
		check(VOID_LAND.outside(at.x, at.y) == 0.0, tag + ": inside the town")
		var ground := VOID_LAND.ground_at(town, at.x, at.y, [n.get_rid()])
		check(n.global_position.y <= ground and n.global_position.y > ground - 4.0,
			tag + ": stands on the ground (%.1f under)" % (ground - n.global_position.y))
		check(not n.find_children("*", "CollisionShape3D", true, false).is_empty(), tag + ": solid")
		var path := INF
		for l in places.links:
			var pa: Array = places.points[l[0]]
			var pb: Array = places.points[l[1]]
			var a2 := Vector2(pa[0], pa[pa.size() - 1])
			var b2 := Vector2(pb[0], pb[pb.size() - 1])
			var kk := 0.0 if a2 == b2 else clampf((at - a2).dot(b2 - a2) / (b2 - a2).length_squared(), 0.0, 1.0)
			path = minf(path, at.distance_to(a2.lerp(b2, kk)))
		check(path > reach + 3.0, tag + ": off the townsfolk's paths (%.1f m)" % path)
		var tree := INF
		if trees:
			for tp in trees.get("positions"):
				var tg: Vector3 = trees.global_transform * tp
				tree = minf(tree, at.distance_to(Vector2(tg.x, tg.z)))
		check(tree > reach * 0.6, tag + ": no tree growing through it (%.1f m)" % tree)
		var race := INF
		for id in races.TRACKS:
			var t: Dictionary = races.TRACKS[id]
			if t.has("points") and not t.has("circuit") and not t.has("scene"):
				for q in t.points:
					race = minf(race, at.distance_to(Vector2(q.x, q.z) if q is Vector3 else Vector2(q)))
		check(race > reach + 6.0, tag + ": off the race lines (%.0f m)" % race)
		var near := INF
		var near_name := ""
		for s in spots:
			var d: float = at.distance_to(spots[s])
			if d < near:
				near = d
				near_name = s
		check(near > reach + 8.0, tag + ": clear of %s (%.1f m)" % [near_name, near])
		# Nothing else put in the town (pickups, crates, hidden places, holes, guardians) under it
		var sq := PhysicsShapeQueryParameters3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = reach
		cyl.height = 6.0
		sq.shape = cyl
		sq.transform = Transform3D(Basis(), Vector3(at.x, ground + 3.2, at.y))
		sq.collide_with_areas = true
		sq.exclude = [n.get_rid()]
		var others := []
		for hit in space.intersect_shape(sq, 16):
			var c := hit.collider as Node
			if c == null or n.is_ancestor_of(c):
				continue
			var nm := String(c.name)
			if nm.contains("Terrain") or nm.contains("Ground") or str(c.get_path()).contains("WorldBounds") or c is StaticBody3D and c.get_parent() is MeshInstance3D and c.get_parent().name.contains("Terrain"):
				continue
			others.append("%s @%s" % [str(c.get_path()).trim_prefix("/root/Town/"), (c as Node3D).global_position.round() if c is Node3D else ""])
		check(others.is_empty(), tag + ": nothing else there %s" % [others])

	# The floating islands
	var isles := land.get_node("Void Isles").get_children()
	check(isles.size() == VOID_LAND.ISLES.size(), "%d floating islands" % isles.size())
	for i in isles:
		var n := i as Node3D
		check(n.global_position.y > 30.0, "%s floats well up (%.0f m)" % [n.name, n.global_position.y])
		check(n.find_children("*", "CollisionShape3D", true, false).is_empty(), "%s is only to look at" % n.name)
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _finish() -> void:
	VOID_LAND.enabled = true
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	print("RESULT %s (%d failed)" % ["PASSED" if failures == 0 else "FAILED", failures])
	quit(1 if failures else 0)
