extends SceneTree

# Checks the climbing vine up the front of the player's house (4 Dec 2026, Hayden: "make the vine climbable";
# tools/build_earth.gd _home_vine, scripts/wall_crawl.gd). With no wall-crawl gift at all: walking into the house's
# bare front wall just stops you, but walking into the vine and keeping on starts you up it, you can't go round off the
# vine onto bare wall, and at the top you pull yourself up onto the roof, which you can stand on.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_home_vine.gd
#
# Your own save and settings are put aside (under their own names) and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.home_vine_test_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.home_vine_test_backup.cfg"
const EARTH := "res://scenes/earth/earth.tscn"

var failures := 0
var game: Node


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	game = root.get_node("Game")
	var settings := root.get_node("Settings")
	settings.use_layout("classic")
	settings.last_device = "keyboard"
	settings.tips = false
	game._reset_state()
	game.needs_creator = false
	game.pending_message = ""
	root.get_node("Clock").set_time(3, 10 * 60.0, true)
	change_scene_to_file(EARTH)
	for i in 900:
		await process_frame
		if current_scene and current_scene.scene_file_path == EARTH and _player() != null:
			break
	await _physics(10)
	var home := current_scene.find_child("My Home", true, false) as Node3D
	var vine := home.get_node_or_null("Vine Climb") as StaticBody3D if home else null
	check(vine != null and vine.is_in_group("vine_climb"), "My Home has its climbing vine")
	check(home != null and home.get_node_or_null("Roof Top") is StaticBody3D, "...and a roof you can stand on")
	if vine == null:
		_finish()
		return
	var p := _player()
	var crawl: Node = p.get("wall_crawl")
	check(not crawl.unlocked(), "(no wall-crawl gift in this game)")
	var out := home.global_basis.z.normalized()                     # the house's front faces its +Z
	var side := home.global_basis.x.normalized()
	var arm := p.get("spring_arm") as Node3D
	var ground := home.global_position.y
	var front := vine.global_position - out * 0.12                  # the wall's face behind the vine
	front.y = ground
	# The bare wall, beside the door away from the vine: just stops you
	var bare: Vector3 = home.global_position + out * (home.to_local(front).z + 1.2) + side * 2.0
	await _stand(p, bare + Vector3(0, 0.9, 0))
	arm.global_rotation = Vector3(0, atan2(out.x, out.z), 0)
	Input.action_press("move_forward")
	await _physics(72)
	Input.action_release("move_forward")
	check(not crawl.active and p.global_position.y < ground + 1.5, "walking into the bare wall just stops you (y %.1f)" % (p.global_position.y - ground))
	# The vine: up it, no gift needed
	var at := vine.global_position + out * 1.0
	at.y = ground + 0.9
	await _stand(p, at)
	arm.global_rotation = Vector3(0, atan2(out.x, out.z), 0)
	Input.action_press("move_forward")
	var started := false
	for i in 60:
		await physics_frame
		if crawl.active:
			started = true
			break
	check(started and crawl.vine_only, "keep walking into the vine and you start up it, no gift needed")
	var mantled := false
	var top := -INF
	for i in 300:
		await physics_frame
		top = maxf(top, p.global_position.y)
		if started and not crawl.active:
			mantled = true
			break
	await _physics(40)
	Input.action_release("move_forward")
	await _physics(30)
	check(mantled and top > ground + 4.0, "you climb to the top of the vine (%.1f m up)" % (top - ground))
	check(p.is_on_floor() and p.global_position.y > ground + 4.5, "...and pull yourself up onto the roof, and stand there (y %.1f)" % (p.global_position.y - ground))
	# Sideways off the vine onto bare wall: not without the gift
	await _stand(p, at)
	arm.global_rotation = Vector3(0, atan2(out.x, out.z), 0)
	Input.action_press("move_forward")
	for i in 60:
		await physics_frame
		if crawl.active:
			break
	await _physics(12)
	Input.action_release("move_forward")
	# The vine's at the house's -x end, so the bare wall is towards +x: the player's right, facing the house
	Input.action_press("move_right")
	var off := -INF                                                 # the furthest along she got while still climbing
	for i in 90:
		await physics_frame
		if crawl.active:
			off = maxf(off, home.to_local(p.global_position).x)
	Input.action_release("move_right")
	check(off > -INF and off < -3.0, "scuttling sideways you can't leave the vine for the bare wall (got to x %.1f)" % off)
	_finish()


func _stand(p: CharacterBody3D, at: Vector3) -> void:
	if p.wall_crawl.active:
		p.wall_crawl.stop()
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.wall_crawl.set("_regrab", 0.0)
	await _physics(4)
	for i in 60:
		await physics_frame
		if p.is_on_floor():
			break
	await _physics(3)


func _player() -> CharacterBody3D:
	return current_scene.get_tree().get_first_node_in_group("player") as CharacterBody3D


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _finish() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "dash"]:
		Input.action_release(a)
	if game:
		game.hold_saves = true
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	print("RESULT %s (%d failed)" % ["PASSED" if failures == 0 else "FAILED", failures])
	quit(1 if failures else 0)
