extends SceneTree

# How much a set of character models costs to draw (Nov 29 2026, Hayden: "make sure they aren't too many triangles and
# going to slow down the game"). Stands <copies> of each model in a crowd, all playing their walk, in a simple lit
# scene with shadows, and times frames on the CPU and GPU for a few seconds; then the same scene with nobody in it, so
# the characters' own share is the difference. Opens a window (not --headless). Touches no save.
#
#   godot --path "Godot Project/my-world" --script res://tools/perf_characters.gd -- <label> <copies> <model> [<model>...]
#
# Prints "PERF <label> empty cpu gpu | crowd cpu gpu | per character gpu", milliseconds.

var label := ""
var copies := 3
var models: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	label = args[0]
	copies = int(args[1])
	models = args.slice(2)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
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
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-45, 35, 0)
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(40, 40)
	world.add_child(floor_mesh)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var n := models.size() * copies
	var cols := int(ceil(sqrt(n)))
	cam.look_at_from_position(Vector3(0, 4.5, cols * 1.4 + 3.0), Vector3(0, 0.5, 0))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var empty := await _measure()
	var i := 0
	for c in copies:
		for m in models:
			var body: Node3D = load(m).instantiate()
			world.add_child(body)
			body.position = Vector3((i % cols - cols / 2.0) * 1.3, 0, (i / cols - cols / 2.0) * 1.3)
			var anim: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
			if anim:
				anim.play("walk" if anim.has_animation("walk") else "idle")
				anim.seek(randf() * anim.current_animation_length, true)
			i += 1
	var crowd := await _measure()
	print("PERF %s empty cpu %.2f gpu %.2f | crowd of %d cpu %.2f gpu %.2f | per character gpu %.3f cpu %.3f" % [
		label, empty.x, empty.y, n, crowd.x, crowd.y, (crowd.y - empty.y) / n, (crowd.x - empty.x) / n])
	quit()


func _measure() -> Vector2:
	for k in 60:
		await process_frame
	var cpu := 0.0
	var gpu := 0.0
	var frames := 240
	for k in frames:
		await process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	return Vector2(cpu / frames, gpu / frames)
