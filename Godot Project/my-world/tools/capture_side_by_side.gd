extends SceneTree

# Two characters side by side in Godot at play size, to compare a remade model with the one in the game: stills from
# the front, 3/4, side and from a play-camera distance, then walk frames (for a GIF). Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_side_by_side.gd -- <output folder> <left model> <right model>
#
# Touches no save (like capture_nina_detail.gd: it builds its own little world and never starts the game).

var out_dir := "user://side_by_side"
var models := ["res://models/characters/nina.glb", "res://models/characters/nina_trellis.glb"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 2:
		models = [args[1], args[2]]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1200, 800))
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
	(floor_mesh.mesh as PlaneMesh).size = Vector2(12, 12)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.62, 0.5)
	floor_mesh.material_override = fm
	world.add_child(floor_mesh)
	var players: Array[AnimationPlayer] = []
	var xs := [-0.75, 0.75]
	for i in 2:
		var body: Node3D = load(models[i]).instantiate()
		world.add_child(body)
		body.position.x = xs[i]
		# both stand 1.2 m tall, so the old one is scaled to match the new one's height for a fair look
		var anim: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
		if anim:
			players.append(anim)
		print("MODEL ", models[i], " animations ", anim.get_animation_list() if anim else [])
	_pose(players, "idle", 0.3)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	# glTF -Y forward comes in facing +Z, so the camera sits on +Z to see their faces
	var shots := [
		["01_front", Vector3(0, 0.8, 3.2), Vector3(0, 0.6, 0)],
		["02_three_quarter", Vector3(2.0, 1.0, 2.6), Vector3(0, 0.6, 0)],
		["03_faces", Vector3(0, 1.0, 1.7), Vector3(0, 0.85, 0)],
		["04_play_camera", Vector3(0, 2.6, 6.0), Vector3(0, 0.6, 0)],
		["05_back", Vector3(-0.6, 0.9, -3.0), Vector3(0, 0.6, 0)],
	]
	for s in shots:
		cam.look_at_from_position(s[1], s[2])
		await _shot(s[0])
	cam.look_at_from_position(Vector3(2.0, 1.0, 2.6), Vector3(0, 0.6, 0))
	for anim_name in ["walk", "wave", "jump"]:
		var length := 1.0
		for p in players:
			if p.has_animation(anim_name):
				length = p.get_animation(anim_name).length
		for f in 30:
			_pose(players, anim_name, length * f / 30.0)
			await _shot("%s_%02d" % [anim_name, f])
	quit()


func _pose(players: Array[AnimationPlayer], anim_name: String, t: float) -> void:
	for p in players:
		if p.has_animation(anim_name):
			p.play(anim_name)
			p.seek(t, true)
			p.pause()


func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("SHOT ", path)
