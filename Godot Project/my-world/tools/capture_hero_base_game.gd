extends SceneTree

# hero_base in the real game (Dec 3 2026), for Hayden to see before the hero rework is merged: the creator's Body,
# Face and Hair tabs (a girl-ish and a boy-ish hero, three hairstyles, two eye styles), the hero on Earth's town green
# and in the Void, frames for GIFs of walking, running, jumping, swimming, climbing a wall and a skate ollie and
# grind, an old save's hero after migration, and wardrobe pieces (a hat, a top, shoes) on the new body.
# Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_hero_base_game.gd -- <output folder>
#
# Stills are <name>.png; GIF frames are gif_<name>/<nnn>.png (tools put them together outside Godot). Run through
# tools/quiet_run.py, which gives it its own user:// (the save is put aside and back here too).

const SAVE := "user://save.json"
const BACKUP := "user://save.hero_base_capture_backup.json"
const EARTH := "res://scenes/earth/earth.tscn"
const TOWN := "res://scenes/town/town.tscn"
const PARK := "res://scenes/skate/test_park.tscn"

var out_dir := "user://hero_base_game"
var cam: Camera3D
var _had_save := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	create_timer(900.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _girl() -> Dictionary:
	var h := Hero.blank(true)
	h.name = "Luna"
	h.hairstyle = 13                                       # twin tails
	h.colors = {"hair": 6, "fur": 21, "eyes": 14}
	h.face["eye_style"] = "star"
	h.face["lashes"] = "long"
	h.face["marks"] = ["freckles"]
	h.shape["cheeks"] = 0.4
	return h


func _boy() -> Dictionary:
	var h := Hero.blank(false)
	h.name = "Max"
	h.hairstyle = 26                                       # quiff
	h.colors = {"hair": 5, "fur": 23}
	h.face["mouth"] = "grin"
	h.face["teeth"] = "gap"
	h.shape["jaw"] = 0.5
	h.shape["build"] = 0.4
	return h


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
	clock.set_time(3, 11 * 60.0, true)
	clock.set_earth_time(12 * 60.0, true)                  # midday on Earth, so the hero's in daylight
	root.get_node("Quests").state[root.get_node("FirstNight").ID] = {"step": 0, "done": true, "since_day": 1}
	root.get_node("Portals").cleared_worlds.append("dark_hollow")
	root.get_node("Portals").cleared_worlds.append("tide_reef")
	game.give_item("skateboard")
	game.hero = _girl()
	await _earth()
	await _town()
	await _park()
	_finish()


func _player() -> CharacterBody3D:
	return current_scene.get_tree().get_first_node_in_group("player") as CharacterBody3D


func _earth() -> void:
	change_scene_to_file(EARTH)
	await _frames(30)
	var game := root.get_node("Game")
	var p := _player()
	var creator := root.get_node("Creator")
	# The creator: a girl-ish hero, then a boy-ish one
	for who in ["girl", "boy"]:
		game.hero = _girl() if who == "girl" else _boy()
		p.call("set_rider", "hero", false)
		game.equipment_changed.emit()
		creator.open(false)
		await _frames(10)
		for tab in ["Body", "Face", "Hair"]:
			creator._tab = tab
			creator._fill()
			await _frames(8)
			await _shot("creator_%s_%s" % [who, tab.to_lower()])
		creator.close()
		await _frames(10)
	p.get_node("HUD").visible = false
	# On the town green, by the gazebo: a third hairstyle (a long braid)
	game.hero = _girl()
	game.hero.hairstyle = 16
	game.hero.face["eye_style"] = "plain"
	game.equipment_changed.emit()
	var gz := current_scene.find_child("Gazebo", true, false) as Node3D
	var green: Vector3 = (gz.global_position if gz else Vector3.ZERO) + Vector3(0, 0, 7)
	green.y = EarthLand.height(green.x, green.z) + 0.9
	p.global_position = green
	p.velocity = Vector3.ZERO
	(p.get_node("Visual") as Node3D).rotation.y = 0.0
	await _frames(30)
	cam = Camera3D.new()
	cam.fov = 45
	current_scene.add_child(cam)
	cam.make_current()
	var feet := p.global_position - Vector3(0, 0.9, 0)
	_look(feet + Vector3(1.2, 1.3, 3.4), feet + Vector3(0, 0.6, 0))
	await _frames(6)
	await _shot("earth_town_green")
	_look(feet + Vector3(0.0, 1.0, 0.75), feet + Vector3(0, 0.93, 0))
	await _frames(4)
	await _shot("earth_face_close")
	# An old save's hero, after migration: a he/him hippo with a mohawk and cocoa skin
	game.hero = Hero.migrate({"name": "Max", "pronouns": "he", "body": "hippo", "hairstyle": 7, "colors": {"fur": 3, "hair": 5},
		"height": 1.1, "head": 1.1, "build": 1.2})
	p.call("set_rider", "hero", false)
	game.equipment_changed.emit()
	await _frames(10)
	_look(feet + Vector3(0.9, 1.3, 2.8), feet + Vector3(0, 0.65, 0))
	await _frames(4)
	await _shot("old_save_hero_migrated")
	# Wardrobe pieces on the new body: a hat, a top and shoes
	game.hero = _girl()
	game.outfits["hero"] = {"head": "propeller_cap", "top": "galaxy_tee", "feet": "rainbow_sneakers", "face": "star_glasses"}
	p.call("set_rider", "hero", false)
	game.equipment_changed.emit()
	await _frames(10)
	_look(feet + Vector3(0.8, 1.2, 2.6), feet + Vector3(0, 0.6, 0))
	await _frames(4)
	await _shot("wardrobe_hat_top_shoes")
	game.outfits["hero"] = {"head": "sk8_beanie", "top": "stripy_shirt", "feet": "moon_boots"}
	game.hero = _boy()
	p.call("set_rider", "hero", false)
	game.equipment_changed.emit()
	await _frames(10)
	await _shot("wardrobe_beanie_shirt_boots")
	game.outfits["hero"] = {}
	game.hero = _girl()
	p.call("set_rider", "hero", false)
	game.equipment_changed.emit()
	cam.queue_free()
	cam = null
	(p.get("spring_arm") as Node).get("camera").make_current()
	await _frames(10)
	# Walking (a light push of the stick), running, jumping: in the game's own camera
	await _gif("walk", "move_forward", 0.4, 60)
	p.global_position = green
	await _frames(10)
	await _gif("run", "move_forward", 1.0, 60)
	p.global_position = green
	await _frames(10)
	Input.action_press("jump")
	await _gif("jump", "", 0.0, 45)
	Input.action_release("jump")
	# Swimming in Willow Pond (and under, as Otto's taught them)
	var pond := Vector3(EarthLand.POND.x, 0, EarthLand.POND.y)
	p.global_position = pond + Vector3(0, EarthLand.WATER_Y - 0.5, 0)
	p.velocity = Vector3.ZERO
	await _frames(40)
	await _gif("tread", "", 0.0, 40)                      # (first, in the middle: a swim forward ends up ashore)
	await _gif("swim", "move_forward", 1.0, 60)


func _town() -> void:
	# In the Void, and up a wall
	change_scene_to_file(TOWN)
	await _frames(40)
	# (a Time Quake cutscene can start on arriving: skip it, as "Space to skip" says, before anything else)
	for i in 8:
		for act in ["jump", "ui_accept"]:
			var e := InputEventAction.new()
			e.action = act
			e.pressed = true
			Input.parse_input_event(e)
			var u := InputEventAction.new()
			u.action = act
			Input.parse_input_event(u)
		await create_timer(0.4).timeout
	await _frames(30)
	var s := current_scene as Node3D
	var p := _player()
	p.get_node("HUD").visible = false
	var crawl: Node = p.get("wall_crawl")
	cam = Camera3D.new()
	cam.fov = 45
	s.add_child(cam)
	cam.make_current()
	var feet := p.global_position - Vector3(0, 0.9, 0)
	_look(feet + Vector3(1.2, 1.3, 3.4), feet + Vector3(0, 0.6, 0))
	await _frames(10)
	await _shot("void_hero")
	cam.queue_free()
	cam = null
	(p.get("spring_arm") as Node).get("camera").make_current()
	var hit := {}
	for c in [Vector2(-12, -15), Vector2(80, 6), Vector2(-72, 49)]:
		hit = _find_wall(s, c)
		if not hit.is_empty():
			break
	if hit.is_empty():
		print("NO WALL")
		return
	var n: Vector3 = hit.normal
	n.y = 0.0
	n = n.normalized()
	var at: Vector3 = hit.position + n * 0.4
	at.y = (hit.position as Vector3).y + 1.2
	p.global_position = at
	crawl.start(n)
	# (the climb's stick is camera-relative: the game's camera faces the wall, so "forward" is up it)
	(p.get("spring_arm") as Node3D).rotation.y = atan2(n.x, n.z)
	await _frames(20)
	cam = Camera3D.new()
	cam.fov = 50
	s.add_child(cam)
	cam.make_current()
	var side := n.cross(Vector3.UP)
	_look(at + n * 4.0 + side * 2.0 + Vector3(0, 1.2, 0), at + Vector3(0, 0.8, 0))
	await _gif("climb", "move_forward", 1.0, 60)
	await _gif("ledge_hang", "", 0.0, 30)
	crawl.stop()
	cam.queue_free()
	cam = null


func _park() -> void:
	# On the board: an ollie, then a grind down the stair set's handrail (as tools/capture_skate.gd sets them up)
	change_scene_to_file(PARK)
	await _frames(20)
	var p := _player()
	p.get_node("HUD").visible = false
	var game := root.get_node("Game")
	if not game.riding:
		game.toggle_skateboard()
	await _frames(10)
	var s: Node = p.get_node("Skate")
	p.global_position = Vector3(0, 0.9, 12)
	p.velocity = Vector3(0, 0, -6)
	s._yaw = PI
	await _frames(10)
	Input.action_press("jump")
	await _frames(12)
	Input.action_release("jump")
	await _gif("ollie", "", 0.0, 45)
	var hr := current_scene.find_child("Stair Set", true, false).find_child("Handrail East", true, false) as GrindRail
	if hr:
		var at: Vector3 = hr.point_at(hr.length() * 0.2)
		p.global_position = at + Vector3(0, 1.2, 0)
		p.velocity = Vector3(0, -1, 5)
		s._pop()
		s._try_grind()
		await _gif("grind", "", 0.0, 40)


func _gif(name: String, action: String, strength: float, frames: int) -> void:
	# Frames for a GIF: every second frame, a third of the window's size
	var dir := out_dir.path_join("gif_" + name)
	DirAccess.make_dir_recursive_absolute(dir)
	if action != "":
		Input.action_press(action, strength)
	var clips := {}
	var a: AnimationPlayer = _player().get("anim")
	for i in frames:
		await process_frame
		if a:
			clips[a.assigned_animation] = true
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.resize(img.get_width() / 2, img.get_height() / 2)
			img.save_png(dir.path_join("%03d.png" % (i / 2)))
	if action != "":
		Input.action_release(action)
	print("GIF ", name, " clips ", clips.keys())


func _find_wall(s: Node3D, around: Vector2) -> Dictionary:
	var space := s.get_world_3d().direct_space_state
	var p := _player()
	var wc: GDScript = load("res://scripts/wall_crawl.gd")
	for r in [6.0, 9.0, 12.0, 15.0, 20.0]:
		for k in 16:
			var a := k * TAU / 16.0
			var from2: Vector2 = around + Vector2(cos(a), sin(a)) * r
			var g: Vector3 = root.get_node("Remnants").ground_at(from2)
			for j in 8:
				var b := j * TAU / 8.0
				var from := g + Vector3(0, 1.2, 0)
				var to := from + Vector3(cos(b), 0, sin(b)) * 5.0
				var q := PhysicsRayQueryParameters3D.create(from, to)
				q.exclude = [p.get_rid()]
				var hit := space.intersect_ray(q)
				if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.1 or not wc.climbable(hit.collider):
					continue
				var hp: Vector3 = hit.position
				var n: Vector3 = hit.normal
				var q2 := PhysicsRayQueryParameters3D.create(hp + n * 0.3 + Vector3(0, 2.6, 0), hp - n * 0.8 + Vector3(0, 2.6, 0))
				q2.exclude = [p.get_rid()]
				if not space.intersect_ray(q2).is_empty():
					return hit
	return {}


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
