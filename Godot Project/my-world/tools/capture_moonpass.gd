extends SceneTree

# Pictures and frame times of walking from the Void into the Midnight Quarter through the Moonpass
# (scripts/quarter_stream.gd): the town looking north at the pass, the mouth, the gorge, round the bend to the tower,
# the quarter from above and the Stargazers' Ring with its fireflies. Then frame times (average and worst, in ms) in
# town with nothing of the quarter there, while it's being built as you come near, and standing inside it.
# Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_moonpass.gd -- <output folder>
#
# Your own save and settings are put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.moonpass_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.moonpass_capture_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"

var out_dir := "user://moonpass_shots"
var cam: Camera3D
var report := PackedStringArray()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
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
	clock.set_time(3, 13 * 60.0, true)
	change_scene_to_file(TOWN)
	await _frames(30)
	var town := current_scene as Node3D
	var p := town.find_child("Player", true, false) as CharacterBody3D
	(p.get_node("HUD") as CanvasLayer).visible = false
	var st := town.get_node("Quarter Stream Midnight")

	# Frame times in town, nothing of the quarter there
	p.global_position = Vector3(-20, 2, -60)
	await _frames(60)
	await _time("in town, quarter not loaded (looking north)", 180)

	# Coming near: it's read and built ahead of you, a piece a frame
	p.global_position = Vector3(-20, 2, -150)
	var worst := 0.0
	var total := 0.0
	var n := 0
	var t0 := Time.get_ticks_msec()
	while not st.is_built() and Time.get_ticks_msec() - t0 < 60000:
		var a := Time.get_ticks_usec()
		await process_frame
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		worst = maxf(worst, ms)
		total += ms
		n += 1
	_line("while the quarter is built as you come near: %d frames over %.1f s, average %.1f ms, worst %.1f ms" %
		[n, (Time.get_ticks_msec() - t0) / 1000.0, total / maxf(n, 1), worst])
	await _frames(30)

	var oy: float = st.get("origin_y")
	_new_cam()
	await _view("01_town_looking_north_at_the_pass", Vector3(-6, 9, -195), Vector3(-20, 6, -262), 20)
	p.global_position = Vector3(-18, 1.5, -238)
	await _physics(10)
	await _view("02_the_pass_mouth", Vector3(-17, 3.2, -244), Vector3(-19, 3.0, -275), 12)
	p.global_position = Vector3(-18, 1.5, -268)
	await _physics(10)
	await _view("03_in_the_gorge", Vector3(-16.5, 2.8, -266), Vector3(-19, 3.5, -300), 12)
	p.global_position = Vector3(-19, 1.5, -295)
	await _physics(10)
	await _view("04_round_the_bend_the_tower", Vector3(-18.5, 3.0, -292), Vector3(-20, oy + 9.0, -370), 12)
	await _view("05_from_above", Vector3(50, 110, -200), Vector3(-20, 0, -330), 12)
	p.global_position = Vector3(-20, 1.5, -330)
	await _frames(30)
	await _time("standing in the Midnight Quarter", 180)
	await _view("06_stargazers_ring_fireflies", Vector3(-46, 4.0, -316), Vector3(-58, oy + 1.5, -326), 12)
	await _view("07_looking_back_at_the_pass", Vector3(-24, 4.0, -320), Vector3(-19, 4.0, -262), 12)

	# Going away: it's freed
	p.global_position = Vector3(-20, 2, -20)
	await _frames(40)
	_line("walked away, quarter freed: %s" % str(st.get("level") == null))
	var f := FileAccess.open(out_dir.path_join("frame_times.txt"), FileAccess.WRITE)
	f.store_string("\n".join(report) + "\n")
	_finish()


func _time(what: String, frames: int) -> void:
	var worst := 0.0
	var total := 0.0
	for i in frames:
		var a := Time.get_ticks_usec()
		await process_frame
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		worst = maxf(worst, ms)
		total += ms
	_line("%s: average %.1f ms, worst %.1f ms" % [what, total / frames, worst])


func _line(s: String) -> void:
	report.append(s)
	print("TIME ", s)


func _new_cam() -> void:
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 900.0
	current_scene.add_child(cam)
	cam.make_current()


func _view(file: String, at: Vector3, look: Vector3, settle := 8) -> void:
	cam.make_current()
	cam.global_position = at
	cam.look_at(look)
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
