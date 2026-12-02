extends SceneTree

# Pictures of a clock quarter's landform (scripts/quarter_land.gd): coming in, from above, out to the ridges, the
# frozen tarn and the base against the hills. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_quarter_land.gd -- <folder> <quarter> [--flat]
#
# --flat puts the old flat ground back, for "before" pictures. Your save and settings are put aside and put back.

const SAVE := "user://save.json"
const BACKUP := "user://save.quarter_land_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.quarter_land_capture_backup.cfg"

# [camera, look] for each view, in the quarter's own space (+Z is the town's side)
const VIEWS := {
	"midnight": [
		["a_coming_in", Vector3(0, 3.2, 80), Vector3(0, 4, 0)],
		["b_from_above", Vector3(70, 70, 90), Vector3(0, 0, -5)],
		["c_to_the_ridges", Vector3(6, 6, 20), Vector3(-10, 8, -95)],
		["d_the_tarn", Vector3(8, 5, 56), Vector3(32, 0, 34)],
		["e_west_slopes", Vector3(-20, 4, 10), Vector3(-90, 10, -30)],
		["f_star_fields", Vector3(20, 6, 0), Vector3(60, 4, -40)],
		["g_looking_up", Vector3(0, 3, 40), Vector3(0, 60, -10)],
	],
	"dawn": [
		["a_coming_in", Vector3(0, 3.2, 80), Vector3(0, 6, 0)],
		["b_from_above", Vector3(70, 70, 90), Vector3(0, 0, -5)],
		["c_the_river", Vector3(10, 7, -30), Vector3(-30, 0, -62)],
		["d_terraces", Vector3(0, 5, 20), Vector3(60, 10, -60)],
		["e_west", Vector3(-20, 5, 20), Vector3(-90, 10, -10)],
		["f_floating_isles", Vector3(-8, 4, 46), Vector3(40, 26, -60)],
		["g_looking_up", Vector3(0, 3, 40), Vector3(0, 60, -10)],
	],
	"noon": [
		["a_coming_in", Vector3(0, 3.2, 80), Vector3(0, 6, 0)],
		["b_from_above", Vector3(70, 70, 90), Vector3(0, 0, -5)],
		["c_mesas", Vector3(10, 6, 10), Vector3(-60, 12, -60)],
		["d_arch", Vector3(-40, 5, 40), Vector3(-64, 6, 18)],
		["e_east_rim", Vector3(20, 5, 0), Vector3(90, 14, -30)],
		["f_floating_isles", Vector3(-8, 4, 46), Vector3(40, 26, -60)],
		["g_looking_up", Vector3(0, 3, 40), Vector3(0, 60, -10)],
	],
	"dusk": [
		["a_coming_in", Vector3(0, 3.2, 80), Vector3(0, 6, 0)],
		["b_from_above", Vector3(70, 70, 90), Vector3(0, 0, -5)],
		["c_woods", Vector3(10, 5, -10), Vector3(-60, 6, -70)],
		["d_east", Vector3(20, 5, 10), Vector3(90, 6, -20)],
		["e_west", Vector3(-20, 5, 20), Vector3(-90, 6, 0)],
		["f_floating_isles", Vector3(-8, 4, 46), Vector3(40, 26, -60)],
		["g_looking_up", Vector3(0, 3, 40), Vector3(0, 60, -10)],
	],
}

var out_dir := "user://quarter_land_shots"
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	var id: String = args[1] if args.size() > 1 else "midnight"
	if "--flat" in args:
		load("res://scripts/quarter_land.gd").enabled = false
	if "--plain" in args:
		load("res://scripts/quarter_land.gd").whimsy = false
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	create_timer(600.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred(id)


func _run(id: String) -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	root.get_node("Settings").no_damage = true
	root.get_node("Quests").state["first_night"] = {"step": 99, "since_day": 1, "done": true}
	root.get_node("Quarters").counting = false
	root.get_node("Clock").pulls_home = false
	root.get_node("Quarters").enter(id)
	for i in 30:
		await process_frame
	await create_timer(2.0).timeout
	var lv := current_scene as Node3D
	var p := lv.find_child("Player", true, false) as Node3D
	if p and p.has_node("HUD"):
		(p.get_node("HUD") as CanvasLayer).visible = false
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 800.0
	lv.add_child(cam)
	for v in VIEWS.get(id, VIEWS.midnight):
		cam.make_current()
		var at: Vector3 = v[1]
		# Never inside the ground (terraces and hills rise above the old flat floor)
		at.y = maxf(at.y, float(load("res://scripts/quarter_land.gd").at(id, at.x, at.z)) + 2.5)
		cam.global_position = at
		cam.look_at(v[2])
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [id, v[0]]))
		print("SHOT ", v[0])
	_finish()


func _finish() -> void:
	root.get_node("Settings").no_damage = false
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	quit()
