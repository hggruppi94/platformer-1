extends SceneTree

# Checks the holds on the mouse cursor (Game.hold_mouse): every system that needs the cursor (menus, talk choices,
# the creator, a race's results, the title screen) holds it under its own name, and the game only grabs the mouse
# back once nobody does. So closing the pause menu over a race's results, or a talk's choice ending during the skate
# lesson's offer, never hides the cursor another one still needs.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_mouse_lock.gd
#
# Headless runs can't really show or grab a mouse, so the cursor itself is only checked in a window; the holds are
# checked everywhere. Your own save is put aside and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.test_backup.json"

var failures := 0
var windowed := false


class Talker extends Node3D:
	# The least a talker needs for Dialogue.say()
	var display_name := "Tester"

	func begin_talk() -> void:
		pass

	func end_talk() -> void:
		pass


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func shows(want_visible: bool) -> bool:
	if not windowed:
		return true
	return Input.mouse_mode == (Input.MOUSE_MODE_VISIBLE if want_visible else Input.MOUSE_MODE_CAPTURED)


func _initialize() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	windowed = DisplayServer.get_name() != "headless"
	var game := root.get_node("Game")
	var dialogue := root.get_node("Dialogue")
	for who in game.mouse_holders():
		game.hold_mouse(who, false)

	# --- 1. Holds by name ---
	check(not game.mouse_held() and shows(false), "nobody holds the cursor to start with, so the game has the mouse")
	game.hold_mouse(&"race_results", true)
	game.hold_mouse(&"race_results", true)          # (taking it twice is harmless)
	check(game.mouse_holders() == [&"race_results"] and shows(true), "a hold shows the cursor, and says who's holding")
	game.hold_mouse(&"pause_menu", true)
	game.hold_mouse(&"pause_menu", false)
	check(game.mouse_holders() == [&"race_results"] and shows(true),
		"closing the pause menu leaves the race results' cursor (the old bug, worked round by hand before)")
	game.hold_mouse(&"race_results", false)
	game.hold_mouse(&"race_results", false)         # (letting go twice is harmless)
	check(not game.mouse_held() and shows(false), "...and the game grabs the mouse once both have let go")

	# --- 2. Something grabbing the mouse behind a hold doesn't hide the cursor ---
	game.hold_mouse(&"creator", true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await process_frame
	await process_frame
	check(shows(true), "a hold takes the cursor back if something else grabs the mouse")
	game.hold_mouse(&"creator", false)

	# --- 3. A talk's choices don't hide someone else's cursor (the old bug: talk choices over the skate offer) ---
	var talker := Talker.new()
	root.add_child(talker)
	dialogue.say(talker, "Tester", ["Hello!"], "")
	game.hold_mouse(&"skate_lesson", true)
	dialogue._show_choice([{"text": "Yes"}, {"text": "No"}])
	check(&"dialogue" in game.mouse_holders() and shows(true), "a talk's choices hold the cursor")
	dialogue.choose({"text": "Yes"})
	check(game.mouse_holders() == [&"skate_lesson"] and shows(true),
		"picking an answer leaves the skate offer's cursor: %s" % [game.mouse_holders()])
	dialogue._show_choice([{"text": "Yes"}])
	dialogue.end()
	check(game.mouse_holders() == [&"skate_lesson"], "a talk cut short mid-choice lets go of its hold too")
	game.hold_mouse(&"skate_lesson", false)
	check(not game.mouse_held() and shows(false), "...and the game has the mouse again")
	talker.queue_free()
	_finish()


func _finish() -> void:
	root.get_node("Game").hold_saves = true
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
		print("Put your own save back.")
	print("RESULT %s (%d failed)" % ["OK" if failures == 0 else "FAILED", failures])
	quit(failures)
