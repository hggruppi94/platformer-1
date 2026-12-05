extends SceneTree

# Pictures of the four clock quarters on the maps (scripts/map_screen.gd, _draw_quarters()): the Void's whole map
# once they're open, zoomed in on a pass, and the corner minimap at a pass's mouth and inside a quarter.
# Opens a window (not --headless); run it through tools/quiet_run.py:
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_quarter_map.gd -- <output folder>

const TOWN := "res://scenes/town/town.tscn"

var out_dir := "user://quarter_map_shots"
var map: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	create_timer(600.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	var game := root.get_node("Game")
	var quests := root.get_node("Quests")
	var settings := root.get_node("Settings")
	map = root.get_node("TownMap")
	settings.map_hide = []
	settings.minimap = true
	settings.tips = false
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	settings.no_damage = true
	root.get_node("Quarters").counting = false
	# No time quake (and its cutscene) mid-pictures
	root.get_node("Portals").set_process(false)
	var clock := root.get_node("Clock")
	clock.pulls_home = false
	clock.on_earth = false
	clock.set_time(3, 13 * 60.0, true)
	# The map's mist (scripts/explored.gd): a walk from the Market up past the castle clears a trail through it
	var explored := root.get_node("Explored")
	explored.reset()
	# Before The First Night's done: the quarters are misty lands with no names
	quests.state["first_night"] = {"step": 3, "since_day": 1, "done": false}
	change_scene_to_file(TOWN)
	for i in 8:
		await process_frame
	var walker := current_scene.find_child("Player", true, false) as Node3D
	for p in [Vector3(-72, 3, 40), Vector3(-60, 3, 0), Vector3(-30, 3, -40), Vector3(0, 3, -60), Vector3(10, 3, -110),
			Vector3(15, 3, -170), Vector3(60, 3, -60), Vector3(80, 3, 10)]:
		walker.global_position = p
		await create_timer(0.5).timeout
	await create_timer(1.0).timeout
	map.zoom = 1.0
	map.toggle()
	await _shot("00_whole_map_misty_lands")
	map.zoom = 2.0
	map.find_me()
	await _shot("00b_mist_zoomed")
	map.toggle()
	await create_timer(1.0).timeout
	await _shot("00c_minimap_mist_edge")
	map.toggle()
	map.toggle()
	quests.state["first_night"] = {"step": 99, "since_day": 1, "done": true}
	var quarters := root.get_node("Quarters")
	for id in ["midnight", "dawn"]:
		quarters.seconds[id] = 30.0                  # (been to two of them: the others stay misty)
	change_scene_to_file(TOWN)
	for i in 8:
		await process_frame
	var player := current_scene.find_child("Player", true, false) as Node3D
	player.global_position = Vector3(0, 3, -60)
	await create_timer(2.0).timeout
	map.zoom = 1.0
	map.toggle()
	await _shot("01_whole_map_four_quarters")
	map.zoom = 2.0
	map.find_me()
	await _shot("02_map_zoom_2")
	map.toggle()
	var stream := load("res://scripts/quarter_stream.gd")
	for id in ["midnight", "dawn"]:
		var m: Vector2 = stream.mouth_of(id)
		player.global_position = Vector3(m.x, 8, m.y) - Vector3(stream.out_of(id).x, 0, stream.out_of(id).y) * 12.0
		await create_timer(2.0).timeout
		await _shot("03_minimap_at_%s_pass" % id)
	var o: Vector2 = stream.origin_of("midnight")
	player.global_position = Vector3(o.x, 20, o.y)
	var st := current_scene.get_node(str(stream.node_name("midnight")))
	var t0 := Time.get_ticks_msec()
	while not st.is_built() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	player.global_position = Vector3(o.x, float(st.get("origin_y")) + 3.0, o.y)
	await create_timer(3.0).timeout
	await _shot("04_minimap_in_midnight")
	map.toggle()
	map.zoom = 3.0
	map.find_me()
	await _shot("05_map_in_midnight")
	_finish()


func _shot(file: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


func _finish() -> void:
	print("DONE ", ProjectSettings.globalize_path(out_dir))
	quit()
