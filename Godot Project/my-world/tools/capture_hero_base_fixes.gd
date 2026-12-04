extends SceneTree

# Before and after the fixes from the in-game check of hero_base (Dec 3 2026): its own shoes (and the wardrobe's
# rainbow sneakers on them, and moon boots over them), and a beanie on a quiff and on a long braid, the hair squashed
# under it. On Earth's town green at midday. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_hero_base_fixes.gd -- <output folder> <tag>
#
# Shots are <tag>_<name>.png. Run through tools/quiet_run.py (its own user://; the save is put aside and back too).

const SAVE := "user://save.json"
const BACKUP := "user://save.hero_base_fixes_backup.json"
const EARTH := "res://scenes/earth/earth.tscn"

var out_dir := "user://hero_base_fixes"
var tag := "after"
var cam: Camera3D
var _had_save := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		tag = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1000, 800))
	create_timer(300.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	_had_save = FileAccess.file_exists(SAVE)
	if _had_save and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	var game := root.get_node("Game")
	game._reset_state()
	game.needs_creator = false
	game.pending_message = ""
	root.get_node("Settings").tips = false
	var clock := root.get_node("Clock")
	clock.set("pulls_home", false)
	clock.set_earth_time(12 * 60.0, true)
	root.get_node("Quests").state[root.get_node("FirstNight").ID] = {"step": 0, "done": true, "since_day": 1}
	change_scene_to_file(EARTH)
	await _frames(30)
	var p := current_scene.get_tree().get_first_node_in_group("player") as CharacterBody3D
	p.get_node("HUD").visible = false
	var gz := current_scene.find_child("Gazebo", true, false) as Node3D
	var green: Vector3 = (gz.global_position if gz else Vector3.ZERO) + Vector3(0, 0, 7)
	green.y = EarthLand.height(green.x, green.z) + 0.9
	p.global_position = green
	p.velocity = Vector3.ZERO
	(p.get_node("Visual") as Node3D).rotation.y = 0.0
	await _frames(30)
	cam = Camera3D.new()
	cam.fov = 40
	current_scene.add_child(cam)
	cam.make_current()
	var feet := p.global_position - Vector3(0, 0.9, 0)
	var looks := [
		["shoes_own", {}, false, Vector3(0.3, 0.6, 0.5), Vector3(0, 0.05, 0.05)],
		["shoes_rainbow_sneakers", {"feet": "rainbow_sneakers"}, false, Vector3(0.3, 0.6, 0.5), Vector3(0, 0.05, 0.05)],
		["shoes_moon_boots", {"feet": "moon_boots"}, false, Vector3(0.3, 0.6, 0.5), Vector3(0, 0.05, 0.05)],
		["beanie_quiff", {"head": "sk8_beanie"}, true, Vector3(0.55, 1.05, 0.85), Vector3(0, 0.95, 0)],
		["beanie_long_braid", {"head": "sk8_beanie"}, false, Vector3(0.65, 1.0, 0.75), Vector3(0, 0.88, 0)],
		["propeller_cap_quiff", {"head": "propeller_cap"}, true, Vector3(0.55, 1.05, 0.85), Vector3(0, 0.95, 0)],
	]
	# (the shoes on the gazebo's wooden floor: on the green, the grass and clover hid them)
	var deck := green
	if gz:
		var q := PhysicsRayQueryParameters3D.create(gz.global_position + Vector3(0, 1.6, 0), gz.global_position - Vector3(0, 2, 0))
		q.exclude = [p.get_rid()]
		var hit: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			deck = (hit.position as Vector3) + Vector3(0, 0.9, 0)
	for l in looks:
		var on_deck := str(l[0]).begins_with("shoes")
		p.global_position = deck if on_deck else green
		p.velocity = Vector3.ZERO
		feet = p.global_position - Vector3(0, 0.9, 0)
		var boy: bool = l[2]
		var h := Hero.blank(not boy)
		h.hairstyle = 26 if boy else 16                   # the quiff, or the long braid
		h.colors = {"hair": 5, "fur": 22}
		game.hero = h
		game.outfits["hero"] = l[1]
		p.call("set_rider", "hero", false)
		game.equipment_changed.emit()
		await _frames(12)
		feet = p.global_position - Vector3(0, 0.9, 0)     # (where they've settled)
		_look(feet + (l[3] as Vector3), feet + (l[4] as Vector3))
		await _frames(4)
		await _shot("%s_%s" % [tag, l[0]])
	_finish()


func _look(from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file)


func _finish() -> void:
	root.get_node("Game").hold_saves = true
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	elif not _had_save and FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	quit()
