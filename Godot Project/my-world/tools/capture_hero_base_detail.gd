extends SceneTree

# hero_base with and without baked detail (tools/bake_hero_base_detail.py: a normal map and AO on the body), the
# same shots of each under the same light, for Hayden's question "is the baked detail step still needed with the new
# creation pipeline?" (Dec 3 2026). Two lights: Earth daylight (blue sky, warm sun) and the Void's (green sky, cream
# sun, as scripts/day_night.gd colours it). Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_hero_base_detail.gd -- <output folder> <model> <tag>
#
# The shots are <tag>_<light>_<shot>.png. Touches no save.

var out_dir := "user://hero_base_detail"
var model := "res://models/characters/hero_base.glb"
var tag := "unbaked"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		model = args[1]
	if args.size() > 2:
		tag = args[2]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1000, 1000))
	_run.call_deferred()


func _light(world: Node3D, kind: String) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	if kind == "earth":
		sun.light_energy = 1.1
		sun.light_color = Color(1.0, 0.96, 0.88)
		sun.rotation_degrees = Vector3(-38, 35, 0)
	else:
		sm.sky_top_color = Color(0.32, 0.62, 0.36)
		sm.sky_horizon_color = Color(0.78, 0.9, 0.62)
		sm.ground_horizon_color = Color(0.55, 0.7, 0.45)
		sm.ground_bottom_color = Color(0.2, 0.3, 0.2)
		sun.light_energy = 1.0
		sun.light_color = Color(1.0, 0.95, 0.8)
		sun.rotation_degrees = Vector3(-30, -40, 0)
	sky.sky_material = sm
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.add_child(env)
	world.add_child(sun)


func _run() -> void:
	var cam := Camera3D.new()
	cam.fov = 40
	for kind in ["earth", "void"]:
		var world := Node3D.new()
		root.add_child(world)
		_light(world, kind)
		var floor_mesh := MeshInstance3D.new()
		floor_mesh.mesh = PlaneMesh.new()
		(floor_mesh.mesh as PlaneMesh).size = Vector2(8, 8)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(0.55, 0.62, 0.5)
		floor_mesh.material_override = fm
		world.add_child(floor_mesh)
		var body: Node3D = load(model).instantiate()
		world.add_child(body)
		# The same hero on both: a girl with a high ponytail, a mid skin tone, brown hair
		var hero := Hero.blank(true)
		hero.colors = {"hair": 4, "fur": 22}
		Hero._apply_sliders(body, hero, {})
		var anim: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
		if anim and anim.has_animation("idle"):
			anim.play("idle")
			anim.seek(0.3, true)
			anim.pause()
		world.add_child(cam)
		cam.current = true
		# glTF -Y forward comes in facing +Z, so the camera sits on +Z to see the face
		var shots := [
			["1_full_front", Vector3(0.0, 0.62, 2.0), Vector3(0, 0.56, 0)],
			["2_full_34", Vector3(1.3, 0.75, 1.5), Vector3(0, 0.56, 0)],
			["3_face", Vector3(0.0, 0.96, 0.5), Vector3(0, 0.93, 0)],
			["4_clothes", Vector3(0.22, 0.5, 0.58), Vector3(0, 0.45, 0)],
			["5_back_hair", Vector3(-0.3, 0.9, -1.05), Vector3(0, 0.78, 0)],
		]
		for s in shots:
			cam.look_at_from_position(s[1], s[2])
			for i in 10:
				await process_frame
			var img := root.get_texture().get_image()
			var path: String = out_dir.path_join("%s_%s_%s.png" % [tag, kind, s[0]])
			img.save_png(path)
			print("SHOT ", path)
		world.remove_child(cam)
		world.free()
	quit()
