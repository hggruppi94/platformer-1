extends SceneTree

# Screenshots of the school's hero factions (scripts/factions.gd, scripts/faction_fair.gd): the Recruiting Fair in the
# festival bowl from the top of the steps, each booth up close, the Leaderboard, a try-out spot of each faction, the
# parade's banners round the forecourt fountain, and the hero wearing a faction pin. Opens a window (not --headless):
#
#   python tools/quiet_run.py -- godot --path "Godot Project/my-world" --script res://tools/capture_factions.gd -- <folder>
#
# Your own save is put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.capture_backup.json"
const SCHOOL := "res://scenes/school/school.tscn"

var out_dir := "user://faction_shots"
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	create_timer(240.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	var game := root.get_node("Game")
	var clock := root.get_node("Clock")
	var quests := root.get_node("Quests")
	var factions := root.get_node("Factions")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	quests.reset()
	factions.reset()
	quests.state["first_night"] = {"step": 99, "since_day": 1, "done": true}
	for id in factions.ORDER:
		quests.state["tryout_" + id] = {"step": 0, "since_day": 1, "done": false}
	factions.points = {"dawn": 2, "noon": 5, "dusk": 1, "midnight": 3}
	clock.set_time(1, 16 * 60.0, true)
	game.next_spawn = "FromTown"
	change_scene_to_file(SCHOOL)
	for i in 8:
		await process_frame
	await create_timer(1.5).timeout
	var player := current_scene.find_child("Player", true, false) as Node3D
	player.get_node("HUD").visible = false
	player.global_position = Vector3(30, 1, 60)
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 1500
	current_scene.add_child(cam)
	cam.make_current()
	await _view("01_recruiting_fair", Vector3(56, 6.5, 27), Vector3(56, -1.0, 46))
	var fair := current_scene.get_node("Recruiting Fair")
	for k in factions.ORDER.size():
		var id: String = factions.ORDER[k]
		var x: float = fair.ROW_X[k]
		await _view("%02d_booth_%s" % [k + 2, id], Vector3(x + 1.2, 1.0, 39.8), Vector3(x, 0.8, 45.5))
	await _view("06_leaderboard", Vector3(56.5, 1.2, 32.5), Vector3(56, 0.4, 37.5))
	var shot := 7
	for id in factions.ORDER:
		var s := current_scene.get_node("Tryout %s 1" % id.capitalize()) as Node3D
		var p := s.global_position
		await _view("%02d_tryout_%s" % [shot, id], p + Vector3(2.5, 2.4, 2.5), p + Vector3(0, 1.6, 0))
		shot += 1
	await _view("11_parade_round_the_fountain", Vector3(0, 7, 50), Vector3(0, 1.5, 30))
	# The four leaders up close by their booths, seen from the front, to check none floats, sinks, faces away or stands
	# in a stall. Then Nyx's star close up, found by its material, so we can see it glow.
	await _view("13_leaders_close", Vector3(56, 0.6, 38.5), Vector3(56, -0.5, 44))
	var star := _star_centre(current_scene.find_child("Leader Nyx", true, false))
	if star != Vector3.INF:
		await _view("14_nyx_star", star + Vector3(0.35, 0.15, -1.1), star)
	# The hero with the pin: the Highsun Crew's, gold, as they're on top
	factions.member = "noon"
	game.equipment_changed.emit()
	player.global_position = Vector3(56, 0, 34)
	player.rotation.y = 0.0
	await create_timer(0.6).timeout
	var chest := player.global_position + Vector3(0, 0.9, 0)
	await _view("12_faction_pin", chest + Vector3(0.3, 0.25, -1.3), chest)
	_finish()


func _view(file: String, at: Vector3, look: Vector3) -> void:
	cam.global_position = at
	cam.look_at(look)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


# The middle of the first surface whose material is called Star, in the world, from the mesh's resting shape (the
# idle sway only moves it a little). Vector3.INF if there isn't one.
func _star_centre(n: Node) -> Vector3:
	if n == null:
		return Vector3.INF
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null or not mat.resource_name.to_lower().contains("star"):
				continue
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var box := AABB(verts[0], Vector3.ZERO)
			for v in verts:
				box = box.expand(v)
			return mi.global_transform * box.get_center()
	return Vector3.INF


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.remove_absolute(SAVE)
		DirAccess.rename_absolute(BACKUP, SAVE)
	print("DONE ", ProjectSettings.globalize_path(out_dir))
	quit()
