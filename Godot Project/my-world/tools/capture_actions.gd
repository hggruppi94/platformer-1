extends SceneTree

# Contact sheets of the hero's action clips (scripts/action_layer.gd, models/characters/hero_actions.tres): for
# each clip, the body at five moments through it, seen from the front-side, over its idle. No level is loaded and
# no save is touched. Opens a window (not --headless):
#
#   python tools/quiet_run.py -- godot --path "Godot Project/my-world" --script res://tools/capture_actions.gd -- <folder> [body.glb] [clip,clip...]

const BODY := "res://models/characters/human_boy.glb"
const W := 1500
const H := 380
const ActionLayerScript := preload("res://scripts/action_layer.gd")
const SPACING := 1.5
const MOMENTS := [0.15, 0.3, 0.45, 0.6, 0.8]

var out_dir := "user://action_shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	var body_path := args[1] if args.size() > 1 else BODY
	var only: Array = Array(args[2].split(",")) if args.size() > 2 else []
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(W, H))
	root.size = Vector2i(W, H)
	_run.call_deferred(body_path, only)


func _model(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(path), state)
	return doc.generate_scene(state) as Node3D


func _run(body_path: String, only: Array) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.14, 0.22)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.8)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.9
	# From her front-left, a little above: forward goes off to the right of the picture, her throwing arm is nearest
	cam.look_at_from_position(Vector3(SPACING * 2.0 - 4.0, 1.6, 6.0), Vector3(SPACING * 2.0, 0.6, 0.0))
	world.add_child(cam)
	cam.current = true
	# Five bodies side by side, each holding one moment of the clip
	var layers: Array = []
	var players: Array[AnimationPlayer] = []
	for i in MOMENTS.size():
		var m := _model(body_path)
		m.position = Vector3(i * SPACING, 0, 0)
		world.add_child(m)
		var ap := m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		ap.play("idle")
		players.append(ap)
		var skel := m.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var layer: Node = ActionLayerScript.new()
		skel.add_child(layer)
		skel.move_child(layer, 0)
		layers.append(layer)
	var lib: AnimationLibrary = ActionLayerScript.library()
	for clip in lib.get_animation_list():
		if not only.is_empty() and clip not in only:
			continue
		var length := lib.get_animation(clip).length
		for i in layers.size():
			layers[i].play(clip, {"mask": "full", "fade_in": 0.001, "fade_out": 0.001})
			layers[i].time = length * float(MOMENTS[i])
			layers[i].weight = 1.0
			players[i].seek(0.0, true)
		await process_frame
		await process_frame
		for i in layers.size():
			layers[i].time = length * float(MOMENTS[i])
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(out_dir.path_join("action_%s.png" % clip))
		print("shot ", clip)
	quit()
