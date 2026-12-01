extends SceneTree

# Checks every boss's big bar and first-time intro (scripts/boss_hud.gd). Every boss script has a look of its own in
# the table, with a few short words (no more than five, nothing about what comes later). In the Gloop Kingdom: the King
# is tracked from the start, but no bar shows while he sits on his throne; once he's up and you're close it slides up
# along the bottom, edge to edge, his floating meter steps aside, a hit takes a bit off and leaves the pale "just lost"
# part for a moment, and the HUD's messages and the minimap sit over it. The intro doesn't play headless; forced, it
# plays once: everyone's held still, nothing can hurt you, it can be skipped, then everyone moves again, the flag is
# set and it never plays again. Walk away and the bar slides off; pop him and it goes.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_boss_hud.gd
#
# Your own save and settings are put aside and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.boss_hud_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.boss_hud_backup.cfg"
const KINGDOM := "res://scenes/bosses/gloop_kingdom.tscn"
# Every boss with a meter (scripts/boss_bar.gd, or the Gloop King's own) and the id it's known by
const BOSS_IDS := ["gloop_king", "frost_gloop", "riptide_gloop", "glorp_mother", "time_goblin_boss", "dawn_snatcher",
	"crocodillo_boss", "stormram", "guardian_star_well", "guardian_bubble_spring", "guardian_kite_hill", "starhorn",
	"old_ember", "centipede_boss", "captain_glitch", "chaos_giant", "big_buzz", "off_beat", "the_hush", "the_gloam"]
const SPOILERS := ["chaos", "agent", "lieutenant", "master", "skull", "final", "end"]

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	var dialogue := root.get_node("Dialogue")
	var hud := root.get_node("BossHud")
	var map := root.get_node("TownMap")
	game.riding = false
	game._resume = {}
	game.pending_message = ""

	# --- The table ---
	var all_themed := true
	var short := true
	var clean := true
	var styles := {}
	for id in BOSS_IDS:
		if not hud.THEMES.has(id):
			all_themed = false
			print("   no look for ", id)
			continue
		var t: Dictionary = hud.THEMES[id]
		styles[str(t.style)] = true
		var words := str(t.words)
		short = short and words.split(" ", false).size() <= 5
		for w in SPOILERS:
			if id != "chaos_giant" and (" " + words.to_lower() + " ").contains(" " + w + " "):
				clean = false
				print("   ", id, " says ", words)
	check(all_themed, "every boss has a bar of its own (%d)" % BOSS_IDS.size())
	check(styles.size() >= 17, "...in %d different patterns" % styles.size())
	check(short, "...and its intro words are five or fewer")
	check(clean, "...and give nothing away")
	# Every script that makes a meter is in the list
	var missing := []
	for f in DirAccess.get_files_at("res://scripts"):
		if not f.ends_with(".gd") or f == "boss_bar.gd" or f == "boss_hud.gd":
			continue
		var src := FileAccess.get_file_as_string("res://scripts/" + f)
		if src.contains("BossBar.make(") and not f.begins_with("guardian") and not f.begins_with("chaos_fight"):
			if not BOSS_IDS.has(f.get_basename()):
				missing.append(f)
	check(missing.is_empty(), "no boss with a meter is left out %s" % str(missing))

	# --- In the Gloop Kingdom ---
	dialogue.flags.erase(hud.FLAG + "gloop_king")
	change_scene_to_file(KINGDOM)
	await _frames(8)
	await _physics(6)
	var kd := current_scene as Node3D
	var p := kd.find_child("Player", true, false) as CharacterBody3D
	var king := kd.get_node_or_null("The Gloop King") as CharacterBody3D
	check(p != null and king != null, "the kingdom's loaded with the King on his throne")
	if p == null or king == null:
		_finish()
		return
	check(hud._tracked.any(func(e): return e.boss == king), "the King's bar is ready from the start")
	await _secs(0.6)
	check(not hud.showing(), "...but it doesn't show while he sits on his throne")
	p.global_position = kd.global_position + kd.COURT + Vector3(0, 1.0, -6.0)
	kd.call("wake")                                  # (coming into his court wakes him too)
	await _physics(20)
	await _frames(30)
	check(hud.showing() and hud.current.boss == king, "he's up: his big bar slides up along the bottom")
	check(not hud.intro_playing() and not hud.seen_intro("gloop_king"), "...with no intro headless")
	check(not (king.get("_bar") as Node3D).visible, "...and his little floating meter steps aside")
	check(hud._bar.size.x >= hud.get_viewport().get_visible_rect().size.x - 1.0, "...edge to edge")
	check(str(hud._name.text) == "Gloop King", "...with his name over it")
	check(float(map.boss_room()) > 20.0, "the minimap and messages sit over it (%.0f px)" % float(map.boss_room()))
	await _frames(70)
	check(absf(hud._fill - 1.0) < 0.01 and hud._sweep >= 1.0, "it fills up as the fight starts")

	king.hits += 3
	await _physics(2)
	await _frames(2)
	var want: float = 1.0 - 3.0 / float(king.stomps_to_defeat)
	check(absf(hud._fill - want) < 0.01, "a hit takes a bit off (%.2f)" % hud._fill)
	check(hud._chip > hud._fill + 0.1, "...and the pale bit he just lost waits a moment")
	await _secs(2.0)
	check(absf(hud._chip - hud._fill) < 0.02, "...then slides down to it")

	# --- The intro, forced ---
	hud.force = true
	dialogue.flags.erase(hud.FLAG + "gloop_king")
	hud.current = {}
	hud._shown = 0.0
	await _frames(3)
	check(hud.intro_playing(), "forced, the intro plays the first time")
	check(int(hud.cut._i) == 0 and hud.cut._title.text == "", "...starting on the wide shot, no words yet (shot %d)" % int(hud.cut._i))
	check(hud.seen_intro("gloop_king"), "...and remembers it's been seen")
	check(king.process_mode == Node.PROCESS_MODE_DISABLED, "...the King holds still")
	var guards := kd.find_children("Gloop Guard *", "", true, false)
	check(guards.all(func(g: Node) -> bool: return g.process_mode == Node.PROCESS_MODE_DISABLED or not g.is_in_group("enemies")),
		"...and so does everyone else")
	check(p.call("is_invulnerable"), "...and nothing can hurt you")
	var shots: Array = hud.cut.shots
	var named := {}
	for s in shots:
		if str(s.get("title", "")) != "":
			named = s
	check(shots.size() >= 4 and str(named.get("title", "")) == "Gloop King" and str(named.get("caption", "")) != ""
		and named.has("plate"), "...it shows his name and a few words on a name plate (%d shots)" % shots.size())
	var cam_total := 0.0
	for s in shots:
		cam_total += float(s.time)
	check(cam_total < 9.0, "...and it's short (%.1f s)" % cam_total)
	check(hud.cut._film != null and hud.cut._film.visible, "...through the film lens")
	# Every boss has an intro of its own: no two share the same camera moves and name shot.
	var combos := {}
	var all_planned := true
	for id in BOSS_IDS:
		if not hud.INTROS.has(id):
			all_planned = false
			print("   no intro for ", id)
			continue
		var plan: Dictionary = hud.INTROS[id]
		combos[str(plan.moves) + "|" + str(plan.name) + "|" + str(plan.ring)] = true
	check(all_planned, "every boss has an intro of its own")
	check(combos.size() == BOSS_IDS.size(), "...and no two are the same (%d kinds)" % combos.size())
	await _frames(80)
	hud.cut.stop()                                   # (the same as pressing Jump)
	await _frames(3)
	check(not hud.intro_playing(), "it can be skipped")
	check(king.process_mode != Node.PROCESS_MODE_DISABLED, "...and the King moves again")
	check(not p.call("is_invulnerable") or p.get("_invulnerable_timer") > 0.0, "...and you can be bumped again")
	await _frames(30)
	check(hud.showing(), "...and his bar comes up")
	hud.current = {}
	hud._shown = 0.0
	await _frames(5)
	check(not hud.intro_playing(), "the intro never plays twice")
	hud.force = false

	# --- Away, and popped ---
	p.global_position = kd.global_position + Vector3(0, 1.0, 3.0)
	await _physics(10)
	await _secs(0.8)
	check(not hud.showing(), "walk away and the bar slides off")
	p.global_position = kd.global_position + kd.COURT + Vector3(0, 1.0, -6.0)
	await _physics(10)
	await _secs(0.8)
	check(hud.showing(), "come back and it's up again")
	king.set("defeated", true)
	await _secs(0.8)
	check(not hud.showing(), "pop him and it goes")

	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _secs(t: float) -> void:
	await create_timer(t).timeout


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _finish() -> void:
	print("RESULT %s (%d failed)" % ["PASSED" if failures == 0 else "FAILED", failures])
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.rename_absolute(SETTINGS_BACKUP, SETTINGS)
	quit(1 if failures > 0 else 0)
