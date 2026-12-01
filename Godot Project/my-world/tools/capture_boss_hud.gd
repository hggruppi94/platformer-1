extends SceneTree

# Pictures of the bosses' big bars and intros (scripts/boss_hud.gd): the Gloop King's intro in his kingdom (frames for a
# video, every other drawn frame, in <folder>/intro_frames), his bar in the fight after a few hits, then every other
# boss's bar drawn over the same fight (its look, name and pattern; not its own place). Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_boss_hud.gd -- <output folder> [ids...]
#
# Your own save and settings are put aside (under their own names) and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.boss_hud_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.boss_hud_capture_backup.cfg"
const KINGDOM := "res://scenes/bosses/gloop_kingdom.tscn"
const NAMES := {
	"frost_gloop": "Tuskwinter", "riptide_gloop": "Grumblefin", "glorp_mother": "Mama Glorp",
	"time_goblin_boss": "Grandfather Tock", "dawn_snatcher": "The Dawn Snatcher", "crocodillo_boss": "Boulderdillo",
	"stormram": "Stormram", "guardian_star_well": "Glimmerwing", "guardian_bubble_spring": "Old Bubblebeard",
	"guardian_kite_hill": "Ribbontail", "starhorn": "The Seraph", "old_ember": "Old Ember",
	"centipede_boss": "The Centipede", "captain_glitch": "Captain Glitch", "chaos_giant": "Agent of Chaos",
	"big_buzz": "Big Buzz", "off_beat": "The Off-Beat", "the_hush": "The Hush", "the_gloam": "The Gloam",
}

var out_dir := "user://boss_hud_shots"
var only: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	for i in range(1, args.size()):
		only.append(args[i])
	DirAccess.make_dir_recursive_absolute(out_dir + "/intro_frames")
	DisplayServer.window_set_size(Vector2i(1280, 720))
	create_timer(1200.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	root.get_node("Settings").tips = false
	var game := root.get_node("Game")
	game._reset_state()
	game.needs_creator = false
	game.pending_message = ""
	game.hold_saves = true
	var hud := root.get_node("BossHud")
	var dialogue := root.get_node("Dialogue")
	dialogue.flags.erase(hud.FLAG + "gloop_king")
	change_scene_to_file(KINGDOM)
	await _frames(30)
	var kd := current_scene as Node3D
	var p := kd.find_child("Player", true, false) as CharacterBody3D
	var king := kd.get_node("The Gloop King") as CharacterBody3D
	if not (only.is_empty() or only.has("intro")):
		dialogue.set_flag(hud.FLAG + "gloop_king")
	else:
		hud.force = true
		Engine.time_scale = 0.12                     # (slowed, so a slow window still gets every moment: played back at speed)
	p.global_position = kd.global_position + kd.COURT + Vector3(0, 1.0, -7.0)   # (in his court: he wakes)
	p.visual.rotation.y = 0.0
	p.set("_invulnerable_timer", 1.0e6)               # (nothing knocks her out while the slow window catches up)
	king.set("damage", 0)
	game.pending_message = ""

	# The intro
	if only.is_empty() or only.has("intro"):
		var n := 0
		var seen := false
		for i in 4000:
			await process_frame
			seen = seen or hud.intro_playing()
			if seen and not hud.intro_playing():
				break
			if i % 2 == 0 and hud.intro_playing():
				root.get_texture().get_image().save_png("%s/intro_frames/f_%04d.png" % [out_dir, n])
				n += 1
		Engine.time_scale = 1.0
		print("intro: %d frames" % n)
		hud.force = false
	else:
		kd.call("wake")
	for e in get_nodes_in_group("enemies"):
		if e != king:
			e.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(90)
	# The fight, a few hits in: the King's own bar
	king.hits += 4
	await _frames(12)
	_shot("bar_gloop_king")
	await _frames(120)
	_shot("bar_gloop_king_later")

	# Every other boss's bar, over the same fight
	king.set_physics_process(false)                   # (held where he is, his fight still on)
	king.set("hud_fill", 0.62)
	for id in NAMES:
		dialogue.set_flag(hud.FLAG + id)               # (only the look is swapped below: no intros)
	hud.current = hud.current.duplicate()             # (its own copy, so the King's own entry keeps his id)
	for id in NAMES:
		if not only.is_empty() and not only.has(id):
			continue
		hud.current.id = id
		hud.current.title = NAMES[id]
		hud._name.text = NAMES[id]
		hud._chip = 0.74
		hud._chip_wait = 10.0
		await _frames(6)
		_shot("bar_" + id)
	_finish()


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.rename_absolute(SETTINGS_BACKUP, SETTINGS)
	quit()
