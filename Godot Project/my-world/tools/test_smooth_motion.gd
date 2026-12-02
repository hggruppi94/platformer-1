extends SceneTree

# Checks Settings > Display "Smooth motion" (physics interpolation, Dec 2026; scenes/player/player.gd, scripts/settings.gd):
#   - it's on by default, saved with the settings and on the Display tab
#   - only the hero is smoothed: her body "On", everything under her (model, camera rig) "Off", the world "Off"
#   - running, she's drawn part way between her last two steps (smoothed), never somewhere else
#   - a warp (moving her outside her own step) snaps her there: no smear across the map
#   - switching it off turns physics interpolation off
#
#   python tools/quiet_run.py -- godot --headless --path "Godot Project/my-world" --script res://tools/test_smooth_motion.gd

const SAVE := "user://save.json"
const BACKUP := "user://save.smooth_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.smooth_backup.cfg"
const PARK := "res://scenes/skate/test_park.tscn"
const UP := 200.0

var failures := 0
var settings: Node
var p: CharacterBody3D


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	settings = root.get_node("Settings")
	settings.tips = false
	check(settings._defaults.get("smooth_motion") == true, "Smooth motion is on by default")
	check("smooth_motion" in settings._props(), "...it's saved with the settings")
	var src := FileAccess.get_file_as_string("res://scripts/pause_menu.gd")
	check(src.contains("\"Smooth motion\", \"smooth_motion\""), "...and it's on the Display tab")
	settings.set("smooth_motion", true)
	settings.apply()
	check(physics_interpolation, "with it on, physics interpolation is on")

	root.get_node("Game")._resume = {}
	root.get_node("Game").riding = false
	change_scene_to_file(PARK)
	await _frames(6)
	p = current_scene.find_child("Player", true, false) as CharacterBody3D
	if root.get_node("Game").riding:
		root.get_node("Game").toggle_skateboard()
	await _frames(2)
	check(root.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "the world isn't smoothed (it moves every frame already)")
	check(p.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_ON and p.is_physics_interpolated(), "the hero's body is smoothed")
	var all_off := true
	for c in p.get_children():
		all_off = all_off and c.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF
	check(all_off, "...everything under her is Off (the mouse turns the camera at once)")
	check(not p.spring_arm.is_physics_interpolated(), "...the camera rig among them")

	_box(Vector3(0, UP - 0.5, 0), Vector3(200, 1, 200))
	p.global_position = Vector3(0, UP + 1.0, 0)
	p.velocity = Vector3.ZERO
	await _physics(20)

	# Running: drawn between her last two steps, never off that line
	Input.action_press("move_forward")
	await _physics(40)
	var worst := 0.0
	var moved := 0.0
	for i in 20:
		var before: Vector3 = p.global_position
		await physics_frame
		var after: Vector3 = p.global_position
		await process_frame
		var drawn: Vector3 = p.get_global_transform_interpolated().origin
		moved = maxf(moved, before.distance_to(after))
		worst = maxf(worst, Geometry3D.get_closest_point_to_segment(drawn, before, after).distance_to(drawn))
	Input.action_release("move_forward")
	check(moved > 0.02, "she was running (%.3f m a step)" % moved)
	check(worst < 0.05, "she's drawn on the line between her last two steps (%.3f m off at most)" % worst)

	# A warp: snaps there, no smear
	await _physics(10)
	var far := p.global_position + Vector3(60, 0, 0)
	p.global_position = far
	await process_frame
	var drawn_now: Vector3 = p.get_global_transform_interpolated().origin
	check(drawn_now.distance_to(far) < 0.01, "a warp snaps her there at once, no smear (%.2f m off)" % drawn_now.distance_to(far))
	await physics_frame
	await process_frame
	drawn_now = p.get_global_transform_interpolated().origin
	check(drawn_now.distance_to(p.global_position) < 0.5, "...and the step after it too (%.2f m off)" % drawn_now.distance_to(p.global_position))

	# Off
	settings.set("smooth_motion", false)
	settings.apply()
	check(not physics_interpolation, "with Smooth motion off, physics interpolation is off")
	await _physics(3)
	await process_frame
	check(p.get_global_transform_interpolated().origin.distance_to(p.global_position) < 0.001, "...and she's drawn exactly where she is")
	settings.set("smooth_motion", true)
	settings.apply()
	_finish()


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.name = "Test Floor"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	b.add_child(shape)
	current_scene.add_child(b)
	b.global_position = at


func _finish() -> void:
	Input.action_release("move_forward")
	if FileAccess.file_exists(BACKUP):
		DirAccess.remove_absolute(SAVE)
		DirAccess.rename_absolute(BACKUP, SAVE)
		print("Put your own save back.")
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.remove_absolute(SETTINGS)
		DirAccess.rename_absolute(SETTINGS_BACKUP, SETTINGS)
	print("RESULT %s (%d failed)" % ["OK" if failures == 0 else "FAILED", failures])
	quit(failures)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame
