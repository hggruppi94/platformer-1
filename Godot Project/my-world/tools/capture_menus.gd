extends SceneTree

# Screenshots of the menus (scripts/pause_menu.gd, player_menu.gd, ui_juice.gd) in the Void: the pause menu (and the
# moment it pops open), its Settings, a pause menu with every tile, and the player menu. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_menus.gd -- <output folder>
#
# Your own save and settings are put aside (under their own names) and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.menus_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.menus_capture_backup.cfg"

var out_dir := "user://menus_shots"
var _had_save := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	create_timer(1200.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	_had_save = FileAccess.file_exists(SAVE)
	if _had_save and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	game._resume = {}
	game.pending_message = ""
	game.needs_creator = false
	var settings := root.get_node("Settings")
	settings.tips = false
	settings.minimap = true
	var dialogue := root.get_node("Dialogue")
	var quests := root.get_node("Quests")
	dialogue.reset()
	quests.reset()
	var clock := root.get_node("Clock")
	clock.set("pulls_home", false)
	clock.set_time(1, 11 * 60.0, true)
	change_scene_to_file("res://scenes/town/town.tscn")
	for i in 12:
		await process_frame
	var p := current_scene.find_child("Player", true, false) as Node3D
	p.global_position = Vector3(50, 1.0, 44)
	for i in 20:
		await process_frame
	await _shot("00_game")
	var pause := root.get_node("PauseMenu")
	pause.open()
	await process_frame
	await process_frame
	await _shot("01_pause_opening")
	for i in 25:
		await process_frame
	await _shot("02_pause_menu")
	# The next tile picked, as on a controller
	var tiles = pause.box.find_child("Tiles", true, false)
	if tiles and tiles.get_child_count() > 1:
		(tiles.get_child(1) as Control).grab_focus()
		for i in 20:
			await process_frame
		await _shot("03_pause_tile_picked")
	pause._show_settings()
	for i in 10:
		await process_frame
	await _shot("04_settings")
	pause.close()
	# Every tile: skateboard, practice trips
	if not game.has_item("skateboard"):
		game.items.append("skateboard")
	settings.practice_trips = true
	pause.open()
	for i in 25:
		await process_frame
	await _shot("05_pause_every_tile")
	pause.close()
	settings.practice_trips = false
	for i in 4:
		await process_frame
	dialogue.flags["rex_campaign_start"] = true
	dialogue.flags["asked_dash"] = true
	dialogue.flags["bramble_flowers_start"] = true
	quests.check()
	var menu := root.get_node("PlayerMenu")
	menu.auto_tour = false
	menu.open("quests")
	for i in 30:
		await process_frame
	await _shot("06_player_menu")
	menu.show_sheet("hero")
	for i in 20:
		await process_frame
	await _shot("07_player_menu_hero")
	menu.close()
	_finish()


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	elif not _had_save:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.rename_absolute(SETTINGS_BACKUP, SETTINGS)
	quit()
