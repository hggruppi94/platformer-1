extends SceneTree

# Lists every body of water the game draws, place by place (Dec 2 2026: Hayden, "Dont forget the bodies of water. I
# really like the water in the secret garden, can we carry that over to the other worlds"). For each scene it loads the
# place the real way (so the detail pipeline and anything put in at play time is there), waits, then prints every drawn
# mesh whose node, material or shader looks like water, with its material, shader, colour and size.
#   godot --headless --path "Godot Project/my-world" --script res://tools/survey_water.gd [-- <scene path>...]
# Never saves (Game.hold_saves).

const WORDS := ["water", "lake", "pond", "sea", "pool", "creek", "stream", "loch", "river", "spring", "tide", "ocean",
	"fountain", "puddle", "murk", "lagoon", "falls", "moat", "bog", "mire", "well", "basin", "tarn", "surf"]
const SETTLE := 5.0


func _initialize() -> void:
	create_timer(1500.0, true, false, true).timeout.connect(func() -> void: quit(1))
	_run.call_deferred()


func _scenes() -> Array:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		return args
	var out := ["res://scenes/earth/earth.tscn", "res://scenes/town/town.tscn", "res://scenes/school/school.tscn",
		"res://scenes/secret_garden/secret_garden.tscn", "res://scenes/scary_world/scary_world.tscn"]
	for folder in ["res://scenes/portal_worlds", "res://scenes/quarters", "res://scenes/races", "res://scenes/bosses"]:
		var d := DirAccess.open(folder)
		if d == null:
			continue
		for f in d.get_files():
			if f.ends_with(".tscn"):
				out.append(folder + "/" + f)
	return out


func _run() -> void:
	var game := root.get_node("Game")
	game.hold_saves = true
	game.needs_creator = false
	root.get_node("Settings").tips = false
	root.get_node("Clock").set("pulls_home", false)
	for scene in _scenes():
		if change_scene_to_file(scene) != OK:
			print("NO SCENE ", scene)
			continue
		await create_timer(SETTLE).timeout
		print("== ", scene)
		_walk(current_scene)
	quit(0)


func _watery(s: String) -> bool:
	var l := s.to_lower()
	for w in WORDS:
		if l.contains(w):
			return true
	return false


func _describe(m: Material) -> String:
	if m == null:
		return "none"
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return "shader %s (%s)" % [sh.resource_path if sh else "?", m.resource_name]
	if m is StandardMaterial3D:
		var s := m as StandardMaterial3D
		return "std '%s' %s a%.2f" % [m.resource_name, s.albedo_color.to_html(false), s.albedo_color.a]
	return m.get_class()


func _walk(n: Node) -> void:
	if n is GeometryInstance3D and (n as Node3D).is_visible_in_tree():
		var mats: Array[Material] = []
		var gi := n as GeometryInstance3D
		if gi.material_override:
			mats.append(gi.material_override)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mi := n as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var m: Material = mi.get_active_material(i)
				if m:
					mats.append(m)
		elif n is CSGShape3D and n.get("material"):
			mats.append(n.get("material"))
		var hit := _watery(String(n.name))
		for m in mats:
			if _watery(m.resource_name) or (m is ShaderMaterial and (m as ShaderMaterial).shader and _watery((m as ShaderMaterial).shader.resource_path.get_file())):
				hit = true
		if hit:
			var box := gi.get_aabb()
			var g := (n as Node3D).global_transform
			print("  %s | %s | size %s | at %s" % [current_scene.get_path_to(n), ", ".join(mats.map(_describe)),
				(g.basis.get_scale() * box.size).snapped(Vector3.ONE * 0.1), g.origin.snapped(Vector3.ONE * 0.1)])
	for c in n.get_children():
		_walk(c)
