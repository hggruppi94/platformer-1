extends SceneTree

# Checks the hero's action clips (scripts/action_layer.gd, models/characters/hero_actions.tres made by
# tools/make_action_clips.gd) and where the game plays them: every clip is in the library and keyed on the char_kit
# bone names; the hero's skeleton gets an ActionLayer first among its modifiers (before the popper's arm); a clip
# eases in, really bends her bones, and eases out by itself; standing still it takes her whole body and on the move
# only the top half; the roll, the double jump's tuck and getting hurt play theirs; throwing a fizz bomb throws
# overarm (and the popper's arm keeps out of it); a Star Popper shot kicks her arm up with the springy recoil, which
# settles again; and talking, Make, the zipline and the sports games have their moves.
#
#   python tools/quiet_run.py -- godot --headless --path "Godot Project/my-world" --script res://tools/test_actions.gd
#
# Your own save and settings are put aside and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.actions_test_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.actions_test_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"
const CLIPS := ["roll", "hurt", "hurt_head", "interact", "pickup", "shoot", "cast", "punch_jab", "punch_cross", "swing",
	"throw", "shoot_hoop", "kick", "wave", "cheer", "tuck", "hang", "watch"]

var failures := 0
var game: Node
var player: CharacterBody3D


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	game = root.get_node("Game")
	var settings := root.get_node("Settings")
	settings.tips = false
	settings.last_device = "keyboard"
	game._reset_state()
	game.needs_creator = false
	game._resume = {}
	game.pending_message = ""
	game.riding = false

	# --- The library ---
	var layer_script := load("res://scripts/action_layer.gd")
	var lib: AnimationLibrary = layer_script.library()
	check(lib != null, "the action library loads")
	if lib == null:
		_finish()
		return
	var missing := CLIPS.filter(func(c: String) -> bool: return not lib.has_animation(c))
	check(missing.is_empty(), "every action clip is there (missing: %s)" % [missing])
	var bones_ok := true
	for c in lib.get_animation_list():
		var a := lib.get_animation(c)
		for t in a.get_track_count():
			var bone := str(a.track_get_path(t)).get_slice(":", 1)
			if bone not in ["hips", "spine", "chest", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R",
					"forearm.R", "hand.R", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]:
				bones_ok = false
			if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
				bones_ok = false                       # (the creator's leg slider scales the thighs: never key scale)
	check(bones_ok, "clips only key turns (and the hips' position) of the char_kit bones")
	check(lib.get_animation("hang").loop_mode == Animation.LOOP_LINEAR, "hanging from a zipline loops")

	# --- On the hero ---
	change_scene_to_file(TOWN)
	await _frames(6)
	player = current_scene.find_child("Player", true, false) as CharacterBody3D
	check(player != null, "the town has the player")
	if player == null:
		_finish()
		return
	await _physics(20)
	var actions: Node = player.get("actions")
	check(actions != null and is_instance_valid(actions), "her skeleton has an ActionLayer")
	var skel := actions.get_parent() as Skeleton3D
	check(skel.get_child(0) == actions, "...first among its modifiers, so the popper's arm wins over it")
	var len_throw := float(player.call("act", "throw", {"mask": "full"}))
	check(len_throw > 0.5 and len_throw < 1.0, "act(\"throw\") plays it (%.2f s)" % len_throw)
	await _physics(8)
	check(actions.get("current") == "throw" and float(actions.get("weight")) > 0.5,
		"...and it's eased in (weight %.2f)" % float(actions.get("weight")))
	await _physics(int(len_throw * 60.0) + 15)
	check(actions.get("current") == "" and float(actions.get("weight")) == 0.0, "...and it ends by itself")
	check(float(player.call("act", "nonsense")) == 0.0, "a clip that isn't there does nothing")

	# The mask: whole body standing still, only the top half on the move
	player.velocity = Vector3.ZERO
	await _physics(3)
	check(actions.call("_mask_now") == "full", "standing still, a clip takes her whole body")
	player.velocity = Vector3(4, 0, 0)
	check(actions.call("_mask_now") == "upper", "...on the move only the top half, so her legs keep running")
	player.velocity = Vector3.ZERO

	# The roll, the double jump's tuck, getting hurt
	player.call("_try_roll", Vector3(0, 0, 1))
	await _physics(2)
	check(actions.get("current") == "roll", "rolling plays the roll")
	await _physics(60)
	player.velocity = Vector3.ZERO
	game.hp = game.max_hp
	player.call("hurt", 1, player.global_position + Vector3(1, 0, 0))
	await _physics(2)
	check(str(actions.get("current")).begins_with("hurt"), "getting hurt flinches (%s)" % actions.get("current"))
	await _physics(90)

	# Throwing a fizz bomb: overarm, with the popper's arm out of the way
	var arsenal := root.get_node("Arsenal")
	arsenal.reset()
	arsenal.give("fizz", false)
	arsenal.give("popper", false)
	arsenal.current = "fizz"
	var popper: Node = player.get("popper")
	popper.set("_cooldown", 0.0)
	popper.call("shoot", false)
	await _physics(4)
	check(actions.get("current") == "throw", "a fizz bomb is thrown overarm")
	check(float(popper.get("_throwing")) > 0.0, "...and the popper's arm keeps out of it")
	await _physics(70)

	# The Star Popper's recoil: the arm flips up and settles
	arsenal.current = "popper"
	popper.set("_cooldown", 0.0)
	popper.call("shoot", false)
	var popper_arm: Node = skel.get_node_or_null("PopperArm")
	check(popper_arm != null, "the popper's arm is on her skeleton")
	await _physics(5)
	var kicked := float(popper_arm.get("recoil_now")) if popper_arm else 0.0
	check(kicked > 0.05, "a shot kicks her arm up (%.2f rad)" % kicked)
	await _physics(90)
	var settled := float(popper_arm.get("recoil_now")) if popper_arm else 1.0
	check(settled < 0.02, "...and it settles again (%.3f)" % settled)
	popper.set("_cooldown", 0.0)
	popper.call("shoot", true)
	await _physics(5)
	check(popper_arm != null and float(popper_arm.get("recoil_now")) > kicked,
		"a big bubble kicks harder (%.2f)" % (float(popper_arm.get("recoil_now")) if popper_arm else 0.0))
	await _physics(60)

	# The rest of the game's moves are hooked up where they happen
	var src := func(path: String) -> String: return FileAccess.get_file_as_string(path)
	check("\"act\", \"interact\"" in src.call("res://scripts/dialogue.gd")
		and "\"act\", \"wave\"" in src.call("res://scripts/dialogue.gd"), "using things reaches, talking waves hello")
	check("\"act\", \"cast\"" in src.call("res://scripts/make.gd"), "Make sends it out with both hands")
	check("\"act\", \"hang\"" in src.call("res://scripts/zipline.gd")
		and "\"stop_act\", \"hang\"" in src.call("res://scripts/zipline.gd"), "on a zipline she hangs by both hands")
	check("\"act\", \"shoot_hoop\"" in src.call("res://scripts/sport_hoops.gd"), "Hoop Shoot: a two-handed shot")
	check("\"act\", \"kick\"" in src.call("res://scripts/sport_goals.gd"), "Goal Kicks: a real kick")
	check("\"act\", \"swing\"" in src.call("res://scripts/sport_tennis.gd"), "Tennis Rally: a big forehand")
	check("\"act\", \"throw\"" in src.call("res://scripts/sport_broom.gd"), "Sky Sweep: the Sparkball thrown overarm")
	check("\"act\", \"cheer\"" in src.call("res://scripts/sports.gd"), "a medal gets a cheer")
	check("\"act\", \"watch\"" in src.call("res://scripts/hud.gd"), "checking the watch lifts her wrist")

	# The clip really turns her bones: a cheer, the whole body (the skeleton keeps its own poses between frames, so
	# read how many bones it turned)
	player.velocity = Vector3.ZERO
	player.call("act", "cheer", {"mask": "full", "fade_in": 0.01})
	await _physics(12)
	check(int(actions.get("posed")) >= 16 and float(actions.get("weight")) > 0.9,
		"a cheer turns every bone (%d) at full weight" % int(actions.get("posed")))
	print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	game = root.get_node("Game")
	var settings := root.get_node("Settings")
	settings.tips = false
	settings.last_device = "keyboard"
	game._reset_state()
	game.needs_creator = false
	game._resume = {}
	game.pending_message = ""
	game.riding = false

	# --- The library ---
	var layer_script := load("res://scripts/action_layer.gd")
	var lib: AnimationLibrary = layer_script.library()
	check(lib != null, "the action library loads")
	if lib == null:
		_finish()
		return
	var missing := CLIPS.filter(func(c: String) -> bool: return not lib.has_animation(c))
	check(missing.is_empty(), "every action clip is there (missing: %s)" % [missing])
	var bones_ok := true
	for c in lib.get_animation_list():
		var a := lib.get_animation(c)
		for t in a.get_track_count():
			var bone := str(a.track_get_path(t)).get_slice(":", 1)
			if bone not in ["hips", "spine", "chest", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R",
					"forearm.R", "hand.R", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]:
				bones_ok = false
			if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
				bones_ok = false                       # (the creator's leg slider scales the thighs: never key scale)
	check(bones_ok, "clips only key turns (and the hips' position) of the char_kit bones")
	check(lib.get_animation("hang").loop_mode == Animation.LOOP_LINEAR, "hanging from a zipline loops")

	# --- On the hero ---
	change_scene_to_file(TOWN)
	await _frames(6)
	player = current_scene.find_child("Player", true, false) as CharacterBody3D
	check(player != null, "the town has the player")
	if player == null:
		_finish()
		return
	await _physics(20)
	var actions: Node = player.get("actions")
	check(actions != null and is_instance_valid(actions), "her skeleton has an ActionLayer")
	var skel := actions.get_parent() as Skeleton3D
	check(skel.get_child(0) == actions, "...first among its modifiers, so the popper's arm wins over it")
	var len_throw := float(player.call("act", "throw", {"mask": "full"}))
	check(len_throw > 0.5 and len_throw < 1.0, "act(\"throw\") plays it (%.2f s)" % len_throw)
	await _physics(8)
	check(actions.get("current") == "throw" and float(actions.get("weight")) > 0.5,
		"...and it's eased in (weight %.2f)" % float(actions.get("weight")))
	await _physics(int(len_throw * 60.0) + 15)
	check(actions.get("current") == "" and float(actions.get("weight")) == 0.0, "...and it ends by itself")
	check(float(player.call("act", "nonsense")) == 0.0, "a clip that isn't there does nothing")

	# The mask: whole body standing still, only the top half on the move
	player.velocity = Vector3.ZERO
	await _physics(3)
	check(actions.call("_mask_now") == "full", "standing still, a clip takes her whole body")
	player.velocity = Vector3(4, 0, 0)
	check(actions.call("_mask_now") == "upper", "...on the move only the top half, so her legs keep running")
	player.velocity = Vector3.ZERO

	# The roll, the double jump's tuck, getting hurt
	player.call("_try_roll", Vector3(0, 0, 1))
	await _physics(2)
	check(actions.get("current") == "roll", "rolling plays the roll")
	await _physics(60)
	player.velocity = Vector3.ZERO
	game.hp = game.max_hp
	player.call("hurt", 1, player.global_position + Vector3(1, 0, 0))
	await _physics(2)
	check(str(actions.get("current")).begins_with("hurt"), "getting hurt flinches (%s)" % actions.get("current"))
	await _physics(90)

	# Throwing a fizz bomb: overarm, with the popper's arm out of the way
	var arsenal := root.get_node("Arsenal")
	arsenal.reset()
	arsenal.give("fizz", false)
	arsenal.give("popper", false)
	arsenal.current = "fizz"
	var popper: Node = player.get("popper")
	popper.set("_cooldown", 0.0)
	popper.call("shoot", false)
	await _physics(4)
	check(actions.get("current") == "throw", "a fizz bomb is thrown overarm")
	check(float(popper.get("_throwing")) > 0.0, "...and the popper's arm keeps out of it")
	await _physics(70)

	# The Star Popper's recoil: the arm flips up and settles
	arsenal.current = "popper"
	popper.set("_cooldown", 0.0)
	popper.call("shoot", false)
	var popper_arm: Node = skel.get_node_or_null("PopperArm")
	check(popper_arm != null, "the popper's arm is on her skeleton")
	await _physics(5)
	var kicked := float(popper_arm.get("recoil_now")) if popper_arm else 0.0
	check(kicked > 0.05, "a shot kicks her arm up (%.2f rad)" % kicked)
	await _physics(90)
	var settled := float(popper_arm.get("recoil_now")) if popper_arm else 1.0
	check(settled < 0.02, "...and it settles again (%.3f)" % settled)
	popper.set("_cooldown", 0.0)
	popper.call("shoot", true)
	await _physics(5)
	check(popper_arm != null and float(popper_arm.get("recoil_now")) > kicked,
		"a big bubble kicks harder (%.2f)" % (float(popper_arm.get("recoil_now")) if popper_arm else 0.0))
	await _physics(60)

	# The rest of the game's moves are hooked up where they happen
	var src := func(path: String) -> String: return FileAccess.get_file_as_string(path)
	check("\"act\", \"interact\"" in src.call("res://scripts/dialogue.gd")
		and "\"act\", \"wave\"" in src.call("res://scripts/dialogue.gd"), "using things reaches, talking waves hello")
	check("\"act\", \"cast\"" in src.call("res://scripts/make.gd"), "Make sends it out with both hands")
	check("\"act\", \"hang\"" in src.call("res://scripts/zipline.gd")
		and "\"stop_act\", \"hang\"" in src.call("res://scripts/zipline.gd"), "on a zipline she hangs by both hands")
	check("\"act\", \"shoot_hoop\"" in src.call("res://scripts/sport_hoops.gd"), "Hoop Shoot: a two-handed shot")
	check("\"act\", \"kick\"" in src.call("res://scripts/sport_goals.gd"), "Goal Kicks: a real kick")
	check("\"act\", \"swing\"" in src.call("res://scripts/sport_tennis.gd"), "Tennis Rally: a big forehand")
	check("\"act\", \"throw\"" in src.call("res://scripts/sport_broom.gd"), "Sky Sweep: the Sparkball thrown overarm")
	check("\"act\", \"cheer\"" in src.call("res://scripts/sports.gd"), "a medal gets a cheer")
	check("\"act\", \"watch\"" in src.call("res://scripts/hud.gd"), "checking the watch lifts her wrist")

	# The bone really moved (a clip mid-way, read back after the modifiers ran)
	player.call("act", "cheer", {"mask": "full", "fade_in": 0.01})
	var rest_arm := skel.get_bone_rest(arm).basis.get_rotation_quaternion()
	var moved := 0.0
	for i in 20:
		await process_frame
		moved = maxf(moved, rest_arm.angle_to(skel.get_bone_pose_rotation(arm)))
	check(moved > 1.0, "a cheer lifts her right arm well up (%.2f rad from rest)" % moved)
	print("RESULT %s (%d failures)" % ["PASSED" if failures == 0 else "FAILED", failures])
	_finish()


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.rename_absolute(SETTINGS_BACKUP, SETTINGS)
	elif FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(SETTINGS)
	quit(1 if failures > 0 else 0)
