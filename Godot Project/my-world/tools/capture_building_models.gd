extends SceneTree

# Pictures of the AI-made buildings in the game (5 Dec 2026, Hayden's building picks; scripts/building_models.gd):
# each building with a model, from the front and a little to one side, in Stars Hollow at noon and the Void by day.
# With --old it shoots the same spots with the models turned off (WorldDetail.building_models), so the two sets make a
# before and after.
#
#   python tools/quiet_run.py -- godot --path "Godot Project/my-world" --script res://tools/capture_building_models.gd -- <folder> [--old]
#
# Opens a window (not --headless). Your own save and settings are put aside and put back afterwards.

const BUILDING_MODELS := preload("res://scripts/building_models.gd")
const SAVE := "user://save.json"
const BACKUP := "user://save.building_models_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.building_models_capture_backup.cfg"
const EARTH := "res://scenes/earth/earth.tscn"

var out_dir := "user://building_models_shots"
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	create_timer(1200.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	game._reset_state()
	game.needs_creator = false
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	root.get_node("Settings").minimap = false
	var clock := root.get_node("Clock")
	clock.set("pulls_home", false)
	root.get_node("WorldDetail").building_models = not "--old" in OS.get_cmdline_user_args()
	for scene_path in BUILDING_MODELS.SCENES:
		# Earth at noon, the Void late in its morning, so every front is lit
		clock.on_earth = scene_path == EARTH
		if clock.on_earth:
			clock.set_earth_time(12 * 60.0, true)
		else:
			clock.set_time(3, 11 * 60.0, true)
		await _open(scene_path)
		# --only "A,B" shoots just those buildings
		var only := ""
		var ua := OS.get_cmdline_user_args()
		if "--only" in ua and ua.find("--only") + 1 < ua.size():
			only = ua[ua.find("--only") + 1]
		var names: Array = BUILDING_MODELS.SCENES[scene_path].duplicate()
		if scene_path.ends_with("town.tscn"):
			names.append("Haunted House")    # its own swap (scripts/haunted_house.gd), with its mist
			names.append("Portal to Earth")  # the mossy rim round the crack home (scripts/portal.gd)
		for n in names:
			if only != "" and not n in only.split(","):
				continue
			if not n in ["Haunted House", "Portal to Earth"] and not ResourceLoader.exists(BUILDING_MODELS.model_path(scene_path, n)):
				continue
			var g := current_scene.find_child(n, true, false) as Node3D
			if g == null:
				continue
			var b := {"size": Vector3(11, 15, 9)} if n == "Haunted House" else ({"size": Vector3(9, 6, 7)} if n == "Portal to Earth" else BUILDING_MODELS.box_of(g))
			if b.is_empty():
				continue
			# The building's front is its own +Z (the way its door faces); stand out in front, a little to one side
			var s: Vector3 = b.size
			# A model bigger than its room (the rooms that shrank to fit, 5 Dec 2026) is framed by the model
			if g.has_node(BUILDING_MODELS.MODEL_NAME):
				var cs := BUILDING_MODELS._cover(g.get_node(BUILDING_MODELS.MODEL_NAME)).size
				s = Vector3(maxf(s.x, cs.x * 0.75), maxf(s.y, cs.y * 0.8), maxf(s.z, cs.z * 0.75))
			var front := g.global_basis.z.normalized()
			var side := front.cross(Vector3.UP)
			var reach := minf(maxf(s.x, s.y + 4.0) * 1.5 + 9.0, 13.0)   # (Main Street's far side is about 14 m out)
			cam.global_position = g.global_position + front * reach + side * s.x * 0.35 + Vector3.UP * (s.y * 0.5 + 2.5)
			cam.look_at(g.global_position + Vector3.UP * (s.y * 0.55 + 1.0))
			if n == "Portal to Earth":
				# It lies on the ground: look down on it from up and to the side, where the crack runs across the shot
				var c := g.get_node_or_null("Crack") as Node3D
				var at := c.global_position if c else g.global_position
				cam.global_position = at + (c.global_basis.z if c else front) * 7.0 + Vector3.UP * 6.5
				cam.look_at(at)
			await _shot(n.to_snake_case().replace("'", "").replace("&", "and"))
	_finish()


func _open(path: String) -> void:
	change_scene_to_file(path)
	for i in 16:
		await process_frame
	await create_timer(3.5).timeout
	var lw := current_scene.get_node_or_null("Mesh LODs")
	while lw and lw.busy():
		await process_frame
	var player := current_scene.find_child("Player", true, false) as Node3D
	if player:
		player.global_position = Vector3(40, 2, 160)            # out of the shots
		player.visible = false
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	cam = Camera3D.new()
	cam.fov = 55
	cam.far = 3000
	current_scene.add_child(cam)
	cam.make_current()


func _shot(file: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	else:
		# There were no settings before: the ones this saved (tips and the minimap off) must not stay, or the next
		# test starts with tips off (test_opening did, 6 Dec 2026)
		DirAccess.remove_absolute(SETTINGS)
	quit(0)
