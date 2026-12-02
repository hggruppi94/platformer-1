extends SceneTree

# Pictures of the water in every world (Dec 2 2026, scripts/world_water.gd: the Secret Garden's water carried over in
# each world's own colours), and the frame time at a few of them. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_world_water.gd -- <output folder> [--old]
#
# --old takes the same views with the old water (WorldDetail.water off), for before and after; frame times go in
# <folder>/frames_<old|new>.json. Your own save and settings are put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.water_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.water_capture_backup.cfg"

# [file, scene, camera spot, look at, earth?, hour]
const SHOTS := [
	["01_earth_willow_pond", "res://scenes/earth/earth.tscn", Vector3(-58, 14, 24), Vector3(-85, 0, 0), true, 15],
	["02_earth_creek", "res://scenes/earth/earth.tscn", Vector3(-88, 4, -33), Vector3(-97, 0, -50), true, 15],
	["03_void_lake", "res://scenes/town/town.tscn", Vector3(28, 9, 22), Vector3(-2, 0, -10), false, 11],
	["04_void_wishing_well", "res://scenes/town/town.tscn", Vector3(55, 4, -59), Vector3(50, 0, -66), false, 11],
	["05_void_hot_springs", "res://scenes/town/town.tscn", Vector3(-66, 5, 6), Vector3(-70, 0, -4), false, 11],
	["06_school_pool", "res://scenes/school/school.tscn", Vector3(53, 6, -7), Vector3(53, 0, -21), false, 11],
	["07_springs_lagoon", "res://scenes/portal_worlds/rhythm_springs.tscn", Vector3(107, 6, 67), Vector3(98, 0, 56), false, 11],
	["08_springs_hot_spring", "res://scenes/portal_worlds/rhythm_springs.tscn", Vector3(-31, 5, 30), Vector3(-38, 0, 22), false, 11],
	["09_springs_sea", "res://scenes/portal_worlds/rhythm_springs.tscn", Vector3(0, 14, 115), Vector3(0, 0, 170), false, 11],
	["10_springs_crater_lake", "res://scenes/portal_worlds/rhythm_springs.tscn", Vector3(-38, 52, -80), Vector3(-38, 35, -94), false, 11],
	["11_tide_reef_pool", "res://scenes/portal_worlds/tide_reef.tscn", Vector3(10, 8, -15), Vector3(0, 0, -30), false, 11],
	["12_glenmoor_loch", "res://scenes/portal_worlds/glenmoor.tscn", Vector3(14, 5, 12), Vector3(6, 0, 4), false, 11],
]
const FRAMES_AT := ["03_void_lake", "09_springs_sea", "01_earth_willow_pond"]

var out_dir := "user://water_shots"
var old := false
var cam: Camera3D
var frames := {}


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	old = args.has("--old")
	args.erase("--old")
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	# Never save, even if something below goes wrong
	root.get_node("Game").hold_saves = true
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.get_node("WorldDetail").water = not old
	create_timer(1200.0, true, false, true).timeout.connect(_finish)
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
	var loaded := ""
	for s in SHOTS:
		clock.on_earth = s[4]
		if s[4]:
			clock.set_earth_time(s[5] * 60.0, true)
		else:
			clock.set_time(3, s[5] * 60.0, true)
		if s[1] != loaded:
			change_scene_to_file(s[1])
			loaded = s[1]
			await _frames(30)
			await create_timer(4.0).timeout
			_hide_player()
			cam = Camera3D.new()
			cam.fov = 60
			cam.far = 3000
			current_scene.add_child(cam)
		cam.make_current()
		cam.global_position = s[2]
		cam.look_at(s[3])
		_hide_player()
		await _frames(12)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [s[0], "old" if old else "new"]))
		print("SHOT ", s[0])
		if s[0] in FRAMES_AT:
			frames[s[0]] = await _frame_time()
	var f := FileAccess.open(out_dir.path_join("frames_%s.json" % ("old" if old else "new")), FileAccess.WRITE)
	f.store_string(JSON.stringify(frames, " "))
	f.close()
	print("FRAMES ", frames)
	_finish()


func _hide_player() -> void:
	var p := current_scene.find_child("Player", true, false)
	if p:
		(p as Node3D).visible = false
	# Every HUD, minimap and sign card, so only the place shows
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for c in root.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false


func _frame_time() -> float:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _frames(60)
	var t := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t < 3000000:
		await process_frame
		n += 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	return snappedf(3000.0 / n, 0.01)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	quit()
