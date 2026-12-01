extends SceneTree

# Pictures of the clock quarters (scripts/quarters.gd, scripts/quarter_level.gd): each Crossing in the Void, then in
# each quarter the view in from its Crossing, the whole quarter from above, its base close up and the Faction Board.
# Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_quarters.gd -- <output folder> [<quarter>...]
#
# Your own save, settings and play map are put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.quarters_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.quarters_capture_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"

var out_dir := "user://quarter_shots"
var only := []
var cam: Camera3D

# Where each quarter's base is (quarter_level.gd), for the close-up: [camera, look]
const BASE_VIEW := {
	"midnight": [Vector3(22, 12, 22), Vector3(0, 7, -14)],
	"dawn": [Vector3(18, 7, 14), Vector3(0, 4, -14)],
	"noon": [Vector3(26, 16, 30), Vector3(0, 2, -18)],
	"dusk": [Vector3(14, 8, 16), Vector3(0, 2, -10)],
}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	only = args.slice(1)
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	create_timer(900.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	var clock := root.get_node("Clock")
	var quarters := root.get_node("Quarters")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	root.get_node("Settings").no_damage = true
	root.get_node("Quests").state["first_night"] = {"step": 99, "since_day": 1, "done": true}
	quarters.counting = false
	clock.pulls_home = false
	clock.on_earth = false
	clock.set_time(3, 11 * 60.0, true)
	var ids: Array = quarters.ORDER if only.is_empty() else only

	# The Crossings, in the Void by day
	change_scene_to_file(TOWN)
	await _frames(20)
	var town := current_scene as Node3D
	var p := town.find_child("Player", true, false) as CharacterBody3D
	(p.get_node("HUD") as CanvasLayer).visible = false
	_new_cam()
	for id in ids:
		var q: Dictionary = quarters.info(id)
		var c := town.get_node_or_null("Crossing %s" % str(q.hour)) as Node3D
		if c == null:
			continue    # a quarter you walk to (Quarters.SEAMLESS) has no Crossing: tools/capture_moonpass.gd shows it
		var face := Vector3(q.facing.x, 0, q.facing.y)
		p.global_position = c.global_position + face * 14.0 + Vector3(0, 1, 0)
		await _physics(10)
		await _view("00_%s_crossing_in_the_void" % id, c.global_position + face * 16.0 + face.cross(Vector3.UP) * 5.0 + Vector3(0, 4, 0),
			c.global_position + Vector3(0, 4, 0), 16)

	# Each quarter
	var n := 1
	for id in ids:
		quarters.enter(id)
		await _frames(24)
		await create_timer(1.0).timeout
		var lv := current_scene as Node3D
		p = lv.find_child("Player", true, false) as CharacterBody3D
		(p.get_node("HUD") as CanvasLayer).visible = false
		_new_cam()
		var tag := "%02d_%s" % [n, id]
		await _view(tag + "_a_coming_in", Vector3(0, 3.2, lv.IN_Z - 2.0), Vector3(0, 3.0, 0), 20)
		await _view(tag + "_b_from_above", Vector3(70, 70, 90), Vector3(0, 0, -5), 12)
		var bv: Array = BASE_VIEW[id]
		await _view(tag + "_c_the_base", bv[0], bv[1], 10)
		var board: Vector3 = lv.BOARD_AT
		await _view(tag + "_d_faction_board", board + Vector3(-7.5, 3.0, 2.5), board + Vector3(0, 2.2, 0), 8)
		await _view(tag + "_e_looking_back", Vector3(-12, 5, 10), Vector3(0, 4, lv.IN_Z), 8)
		n += 1
	_finish()


func _new_cam() -> void:
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 800.0
	current_scene.add_child(cam)
	cam.make_current()


func _view(file: String, at: Vector3, look: Vector3, settle := 8) -> void:
	cam.make_current()
	cam.global_position = at
	cam.look_at(look)
	await _shot(file, settle)


func _shot(file: String, settle := 4) -> void:
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _physics(k: int) -> void:
	for i in k:
		await physics_frame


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
