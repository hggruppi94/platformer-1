extends SceneTree

# Frames of the corner minimap turning with the camera (Settings.minimap_turns, scripts/map_screen.gd): the camera
# goes all the way round in the Void with two followed quests, one frame a step, for a GIF. Opens a window
# (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_minimap_turn.gd -- <output folder>
#
# Then e.g. ffmpeg -framerate 20 -i <folder>/f_%03d.png out.gif. Your own save is put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.capture_backup.json"
const TOWN := "res://scenes/town/town.tscn"
const STEPS := 72

var out_dir := "user://minimap_turn_shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	create_timer(600.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	var game := root.get_node("Game")
	var dialogue := root.get_node("Dialogue")
	var quests := root.get_node("Quests")
	var settings := root.get_node("Settings")
	settings.minimap = true
	settings.minimap_turns = true
	settings.hud_size = 1.0
	settings.map_hide = []
	settings.apply()
	game._resume = {}
	game.pending_message = ""
	dialogue.reset()
	quests.load_data({"rex_campaign": {"step": 0, "since_day": 1}, "pip_lamps": {"step": 0, "since_day": 1}})
	quests.follow("rex_campaign")
	quests.follow("pip_lamps")
	for id in ["dash", "rex", "pip", "bramble", "tally", "nina", "melody", "heather", "mr_palmer", "bruno"]:
		dialogue.talks[id] = 1
	change_scene_to_file(TOWN)
	for i in 6:
		await process_frame
	root.get_node("Clock").set_time(1, 14 * 60.0, true)
	var player := current_scene.find_child("Player", true, false) as Node3D
	player.global_position = Vector3(-60, 2, 58)
	await create_timer(2.5).timeout
	var arm := current_scene.find_child("SpringArm3D", true, false) as Node3D
	var start := arm.global_rotation.y
	for i in STEPS:
		var yaw := start + TAU * i / STEPS
		arm.global_rotation.y = yaw
		player.get_node("Visual").global_rotation.y = yaw + PI      # (she faces where the camera looks)
		for k in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out_dir.path_join("f_%03d.png" % i))
	print("SHOT ", STEPS, " frames")
	_finish()


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	print("DONE ", ProjectSettings.globalize_path(out_dir))
	quit()
