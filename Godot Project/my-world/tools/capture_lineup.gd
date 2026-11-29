extends SceneTree

# The cast in a row in Godot, for comparing the remade characters with each other: front, three-quarters, back and
# close up, all in their idle, then walk frames (for a GIF). Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_lineup.gd -- <output folder> <model> [<model>...]
#       [anim=<animation for the moving frames, default walk>]
#
# Touches no save (it builds its own little world and never starts the game).

var out_dir := "user://lineup"
var models: Array = []
var zoom := 1.0           # "zoom=<k>": spread out and step back k times (a big boss beside a kid)
var move := "walk"          # the moving frames' animation: "anim=<name>" as the last argument (falls back to walk)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	models = args.slice(1)
	while models.size() > 0 and (str(models[-1]).begins_with("anim=") or str(models[-1]).begins_with("zoom=")):
		var a := str(models.pop_back())
		if a.begins_with("anim="):
			move = a.substr(5)
		else:
			zoom = float(a.substr(5))
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 800))
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-38, 35, 0)
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(16, 16)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.62, 0.5)
	floor_mesh.material_override = fm
	world.add_child(floor_mesh)
	var players: Array[AnimationPlayer] = []
	var gap := 1.05 * zoom
	var x0 := -gap * (models.size() - 1) / 2.0
	for i in models.size():
		var body: Node3D = load(models[i]).instantiate()
		world.add_child(body)
		body.position.x = x0 + gap * i
		var anim: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
		if anim:
			players.append(anim)
			anim.play("idle")
			anim.seek(0.3, true)
			anim.pause()
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	var w := gap * models.size()
	var shots := [
		["01_front", Vector3(0, 0.85, 0.6 + w * 0.75), Vector3(0, 0.55, 0)],
		["02_three_quarter", Vector3(w * 0.5, 1.0, 0.6 + w * 0.6), Vector3(0, 0.5, 0)],
		["03_close", Vector3(0, 0.9, 0.4 + w * 0.45), Vector3(0, 0.75, 0)],
		["04_back", Vector3(-w * 0.2, 0.95, -0.6 - w * 0.75), Vector3(0, 0.55, 0)],
	]
	for s in shots:
		s[1] = Vector3(s[1].x, s[1].y * zoom, s[1].z)
		s[2] = s[2] * zoom
		cam.look_at_from_position(s[1], s[2])
		await _shot(s[0])
	var moving: Array = shots[1] if zoom == 1.0 else shots[0]     # a big boss: film the moves from the front
	cam.look_at_from_position(moving[1], moving[2])
	for p in players:
		p.play(move if p.has_animation(move) else ("walk" if p.has_animation("walk") else "idle"))
	for f in 30:
		for p in players:
			p.seek(f / 30.0 * p.current_animation_length, true)
		await _shot("walk_%02d" % f)
	quit()


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
