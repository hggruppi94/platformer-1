extends SceneTree

# Pictures of walking from the Void into one of the seamless quarters through its pass (scripts/quarter_stream.gd):
# the town looking at the pass, its mouth, the gorge, round the bend, the quarter from above, and looking back.
# Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_quarter_pass.gd -- <output folder> <quarter id>
#
# Your own save and settings are put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.quarter_pass_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.quarter_pass_capture_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"
# Loaded at run time: preloading it here compiles it before the autoloads it reads exist.
var STREAM: GDScript

var out_dir := "user://quarter_pass_shots"
var id := "dawn"
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		id = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	STREAM = load("res://scripts/quarter_stream.gd")
	DisplayServer.window_set_size(Vector2i(1280, 800))
	create_timer(600.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


# A spot in the pass in the level's own space: side metres across, d metres out through the mouth
func _at(side: float, d: float, y: float) -> Vector3:
	var out: Vector2 = STREAM.out_of(id)
	var b := Basis(Vector3.UP, atan2(-out.x, -out.y))
	return STREAM.origin_3d(id, y) + b * Vector3(side, 0, STREAM.OUT - d)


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
	# No time quake (and its cutscene) mid-pictures
	root.get_node("Portals").set_process(false)
	clock.pulls_home = false
	clock.on_earth = false
	clock.set_time(3, 13 * 60.0, true)
	change_scene_to_file(TOWN)
	await _frames(30)
	var town := current_scene as Node3D
	var p := town.find_child("Player", true, false) as CharacterBody3D
	(p.get_node("HUD") as CanvasLayer).visible = false
	var st := town.get_node(str(STREAM.node_name(id)))
	p.global_position = _at(0, -60, 2)
	var t0 := Time.get_ticks_msec()
	while not st.is_built() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await _frames(30)
	var oy: float = st.get("origin_y")
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 900.0
	current_scene.add_child(cam)
	await _view("01_town_looking_at_the_pass", _at(14, -60, 9), _at(0, 6, 6), p, _at(0, -50, 1.5))
	await _view("02_the_pass_mouth", _at(3, -12, 3.2), _at(1, 20, 3.0), p, _at(2, -18, 1.5))
	await _view("03_in_the_gorge", _at(3.5, 10, 2.8), _at(1, 44, 3.5), p, _at(2.5, 12, 1.5))
	await _view("04_round_the_bend", _at(1.5, 39, 3.0), _at(0, 120, oy + 9.0), p, _at(1, 39, 1.5))
	await _view("05_from_above", _at(70, -40, 110), _at(0, 70, 0), p, _at(0, 80, 1.5))
	await _view("06_looking_back_at_the_pass", _at(-4, 80, 4.0), _at(1, 6, 4.0), p, _at(0, 80, 1.5))
	_finish()


func _view(file: String, at: Vector3, look: Vector3, p: CharacterBody3D, stand: Vector3) -> void:
	p.global_position = stand
	p.velocity = Vector3.ZERO
	for i in 20:
		await physics_frame
	cam.make_current()
	cam.global_position = at
	cam.look_at(look)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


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
