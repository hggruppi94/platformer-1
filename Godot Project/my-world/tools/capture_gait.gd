extends SceneTree

# One four-legged character moving along a striped floor in one of its animations, filmed from the side by a camera
# that follows it, so you can see whether its paws stay put on the ground (Rex, Nov 29 2026: comparing his old walk,
# trot and run with new ones). It moves at the speed its own paws go back while they're down (measured from the
# animation), so paws that are planted properly stand still on a stripe. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_gait.gd -- <output folder> <model> <animation> [<paw bone>] [sheet=<n>]
# <animation> can be a list, "walk,trot,run": each plays 1.6 s, cross-fading 0.3 s into the next as the game would,
# the body speeding up with them (to check the change from one gait to the next looks smooth).
# sheet=<n>: instead, n still poses evenly through one loop (sheet_0.png ...), standing still and seen from his left
# so he faces right, to set beside a row of Muybridge's photographs.
#
# Writes frame_00.png ... (two loops of the animation, 15 frames a second) and prints the speed it used.
# Touches no save (it builds its own little world and never starts the game).

var out_dir := ""
var model := ""
var anim_name := "walk"
var paw := "paw_front.L"
var sheet := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	model = args[1]
	anim_name = args[2]
	for extra in args.slice(3):
		if str(extra).begins_with("sheet="):
			sheet = int(str(extra).substr(6))
		else:
			paw = str(extra)
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(900, 500))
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
	sun.rotation_degrees = Vector3(-50, 60, 0)
	world.add_child(sun)
	# a striped floor: a stripe every 10 cm, so a sliding paw shows
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			img.set_pixel(x, y, Color(0.55, 0.62, 0.5) if y < 32 else Color(0.42, 0.5, 0.38))
	var tex := ImageTexture.create_from_image(img)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(4, 40)
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = tex
	fm.uv1_scale = Vector3(1, 200, 1)
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	floor_mesh.material_override = fm
	floor_mesh.position.z = 18
	world.add_child(floor_mesh)

	var body: Node3D = load(model).instantiate()
	world.add_child(body)
	var player: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
	var skel: Skeleton3D = body.find_child("*", true, false) as Skeleton3D
	if skel == null:
		for n in body.find_children("*", "Skeleton3D", true, false):
			skel = n
			break
	if "," in anim_name:
		await _chain(world, body, player, skel, anim_name.split(","))
		quit()
		return
	if not player.has_animation(anim_name):
		print("GAIT no animation ", anim_name, " in ", model, ": ", player.get_animation_list())
		quit()
		return
	player.play(anim_name)
	var length := player.current_animation_length
	var speed := _measure(player, skel, length)
	print("GAIT ", model, " ", anim_name, " length ", length, " s, speed ", speed, " m/s")

	var cam := Camera3D.new()
	cam.fov = 35
	world.add_child(cam)
	cam.current = true
	if sheet > 0:
		for i in sheet:
			player.seek(length * i / sheet, true)
			cam.look_at_from_position(Vector3(-2.6, 0.45, 0), Vector3(0, 0.35, 0))
			await _shot("sheet_%d" % i)
		quit()
		return
	var frames := int(round(length * 2.0 * 15.0))
	for f in frames:
		var t := f / 15.0
		player.seek(fmod(t, length), true)
		body.position.z = speed * t
		cam.look_at_from_position(Vector3(2.6, 0.55, body.position.z), Vector3(0, 0.35, body.position.z))
		await _shot("frame_%02d" % f)
	quit()


func _chain(world: Node3D, body: Node3D, player: AnimationPlayer, skel: Skeleton3D, names: PackedStringArray) -> void:
	var speeds := {}
	for n in names:
		player.play(n)
		speeds[n] = _measure(player, skel, player.current_animation_length)
	print("GAIT chain speeds ", speeds)
	var cam := Camera3D.new()
	cam.fov = 35
	world.add_child(cam)
	cam.current = true
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play(names[0])
	player.seek(0.0, true)
	var dt := 1.0 / 15.0
	var each := 1.6
	var fade := 0.3
	var v: float = speeds[names[0]]
	var f := 0
	for i in names.size():
		if i > 0:
			player.play(names[i], fade)
		var from := v
		var steps := int(round(each / dt))
		for s in steps:
			var k := minf(1.0, s * dt / fade) if i > 0 else 1.0
			v = lerpf(from, speeds[names[i]], k)
			player.advance(dt)
			body.position.z += v * dt
			cam.look_at_from_position(Vector3(2.6, 0.55, body.position.z), Vector3(0, 0.35, body.position.z))
			await _shot("frame_%03d" % f)
			f += 1


func _measure(player: AnimationPlayer, skel: Skeleton3D, length: float) -> float:
	# the paw's height and forward place through the loop; while it's within 1 cm of its lowest it's on the ground,
	# and it goes back there as fast as the body goes forward
	var bone := skel.find_bone(paw)
	if bone < 0:
		return 0.0
	var n := 120
	var pts: Array[Vector3] = []
	for i in n:
		player.seek(length * i / n, true)
		pts.append((skel.global_transform * skel.get_bone_global_pose(bone)).origin)
	var low := INF
	for p in pts:
		low = minf(low, p.y)
	var rates: Array[float] = []
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		if a.y < low + 0.01 and b.y < low + 0.01:
			rates.append(-(b.z - a.z) / (length / n))
	if rates.is_empty():
		return 0.0
	rates.sort()
	return maxf(0.0, rates[rates.size() / 2])


func _shot(name: String) -> void:
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
