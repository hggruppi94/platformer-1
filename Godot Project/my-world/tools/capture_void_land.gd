extends SceneTree

# Pictures of the Void's own landforms (2 Dec 2026, scripts/void_land.gd): the land round the town past its walls, the
# rock towers and crags inside, and the floating islands. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_void_land.gd -- <output folder> [--old]
#
# --old switches the landforms off, for "before" pictures from the same spots. Your own save and settings are put aside
# and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.void_land_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.void_land_capture_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"
const VOID_LAND := preload("res://scripts/void_land.gd")

# name, camera spot, the spot it looks at
const VIEWS := [
	["01_south_from_market", Vector3(-70, 9, 70), Vector3(-40, 8, 170)],
	["02_east_from_lab", Vector3(110, 8, -10), Vector3(220, 14, -40)],
	["03_hoodoos_boulder_hollow", Vector3(-100, 6, -150), Vector3(-134, 10, -195)],
	["04_crags_east_wall", Vector3(112, 7, -168), Vector3(142, 12, -200)],
	["05_isles_over_town", Vector3(10, 30, 40), Vector3(0, 130, -90)],
	["06_high_south_west", Vector3(-40, 70, 30), Vector3(-200, 10, 140)],
	["07_north_ice_crags", Vector3(45, 8, -200), Vector3(46, 14, -250)],
	["08_west_gloop_road", Vector3(-110, 6, 20), Vector3(-200, 10, -3)],
]

var out_dir := "user://void_land_shots"
var old := false


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	if args.size() > 0:
		out_dir = args[0]
	old = args.has("--old")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	create_timer(600.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	VOID_LAND.enabled = not old
	var game := root.get_node("Game")
	var clock := root.get_node("Clock")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	root.get_node("Settings").minimap = false
	clock.pulls_home = false
	clock.on_earth = false
	clock.set_time(3, 11 * 60.0, true)
	change_scene_to_file(TOWN)
	for i in 50:
		await process_frame
	var player := current_scene.find_child("Player", true, false) as Node3D
	if player:
		var hud := player.get_node_or_null("HUD") as CanvasLayer
		if hud:
			hud.visible = false
		player.global_position = Vector3(0, 2, -60)
		player.process_mode = Node.PROCESS_MODE_DISABLED
	var cam := Camera3D.new()
	cam.far = 3000
	cam.fov = 70
	current_scene.add_child(cam)
	cam.make_current()
	var land := current_scene.get_node_or_null("Void Land")
	if land:
		print("VOID LAND rim triangles ", land.get_meta("rim_triangles", 0), " in ", VOID_LAND.last_ms, " ms")
	for v in VIEWS:
		cam.global_position = v[1]
		cam.look_at(v[2])
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var name: String = v[0] + ("_old" if old else "")
		root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
		print("SHOT ", name)
	_finish()


func _finish() -> void:
	VOID_LAND.enabled = true
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	quit()
