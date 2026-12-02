extends SceneTree

# Pictures of the ground's real surfaces (1 Dec 2026, scripts/ground_surfaces.gd and ground_surface.gdshader): the
# Void's meadow, paths, shore, slopes and mossy woods, by day and at night (the glowing threads and fairy rings), and
# Stars Hollow's green and fields. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_ground_surfaces.gd -- <output folder> [--old] [shots]
#
# --old takes the same views with the old ground (WorldDetail.surfaces off), for before and after; --no-zoysia keeps the
# surfaces but leaves the turf flat, without the zoysia cushions (2 Dec 2026). Your own save and
# settings are put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.ground_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.ground_capture_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"
const EARTH := "res://scenes/earth/earth.tscn"

var out_dir := "user://ground_shots"
var cam: Camera3D
var player: CharacterBody3D
var only: PackedStringArray = []


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var old := args.has("--old")
	args.erase("--old")
	if args.has("--no-zoysia"):
		args.erase("--no-zoysia")
		load("res://scripts/ground_surfaces.gd").zoysia = 0.0
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		only = String(args[1]).split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.get_node("WorldDetail").surfaces = not old
	create_timer(900.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	var clock := root.get_node("Clock")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	clock.pulls_home = false
	clock.on_earth = false
	clock.set_time(3, 11 * 60.0, true)

	# The Void by day
	change_scene_to_file(TOWN)
	await _frames(20)
	_grab_player()
	_new_cam()
	await _view("01_void_meadow", _at(20, 70, 1.7), _at(32, 50, 0.0), 14)
	await _view("02_void_meadow_close", _at(24, 62, 0.9), _at(27, 57, 0.0))
	await _view("02b_void_grass_low", _at(22, 66, 0.45), _at(26, 60, 0.0))
	# The wind rolling over the grass: a run of frames for a moving picture (wind_00.png onwards)
	if want("20_wind"):
		cam.global_position = _at(22, 66, 0.6)
		cam.look_at(_at(27, 58, 0.0))
		for i in 40:
			await _shot("20_wind_%02d" % i, 3)
	await _view("03_void_market_path", _at(-40, 60, 1.7), _at(-52, 44, 0.0))
	await _view("04_void_castle_slope", _at(0, -55, 2.0), _at(10, -80, 0.0))
	await _view("05_void_shore", _at(30, 10, 2.0), _at(14, -4, 0.0))
	await _view("06_void_from_above", _at(40, 90, 40.0), _at(-10, 0, 0.0))
	# and at night
	clock.set_time(3, 23 * 60.0, true)
	await _frames(10)
	await _view("07_void_meadow_night", _at(20, 70, 1.7), _at(32, 50, 0.0), 14)
	await _view("08_void_slope_night", _at(0, -55, 2.0), _at(10, -80, 0.0))

	# Stars Hollow
	clock.on_earth = true
	clock.set_earth_time(12 * 60.0, true)
	change_scene_to_file(EARTH)
	await _frames(20)
	_grab_player()
	_new_cam()
	var pp := player.global_position
	await _view("10_earth_ground", pp + Vector3(0, 1.7, 0), pp + Vector3(8, 0, -12), 14)
	await _view("10b_earth_grass_low", pp + Vector3(1, 0.45, 0), pp + Vector3(4, 0, -5))
	await _view("11_earth_ground_wide", pp + Vector3(0, 6, 0), pp + Vector3(30, 0, -40))
	await _view("12_earth_green", _at(0, 30, 3.0), _at(0, 0, 0.0))
	clock.set_earth_time(23 * 60.0, true)
	await _frames(10)
	await _view("13_earth_ground_night", pp + Vector3(0, 1.7, 0), pp + Vector3(8, 0, -12), 14)
	_finish()


func _grab_player() -> void:
	player = current_scene.find_child("Player", true, false) as CharacterBody3D
	if player:
		var hud := player.get_node_or_null("HUD") as CanvasLayer
		if hud:
			hud.visible = false


func _at(x: float, z: float, up: float) -> Vector3:
	# A spot "up" metres over whatever's below x, z
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 300, z), Vector3(x, -50, z))
	var hit := (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	var y: float = hit.position.y if hit else 0.0
	return Vector3(x, y + up, z)


func _new_cam() -> void:
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 2000
	current_scene.add_child(cam)
	cam.make_current()


func any_from(start: String) -> bool:
	# Is any shot starting with this wanted?
	if only.is_empty():
		return true
	for o in only:
		if o.begins_with(start) or start.begins_with(o):
			return true
	return false


func want(file: String) -> bool:
	if only.is_empty():
		return true
	for o in only:
		if file.begins_with(o):
			return true
	return false


func _view(file: String, at: Vector3, look: Vector3, settle := 8) -> void:
	if not want(file):
		return
	cam.make_current()
	cam.global_position = at
	cam.look_at(look)
	await _shot(file, settle)


func _shot(file: String, settle := 4) -> void:
	if not want(file):
		return
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	quit()
