extends SceneTree

# Checks the school's hero factions (scripts/factions.gd, scripts/faction_fair.gd, quests/tryout_*.json,
# quests/faction_*_gift.json). No Recruiting Fair before The First Night's done; then, in the castle school's festival
# bowl, a booth for each faction and the Leaderboard. Every try-out spot stands on a floor with room for the player.
# Try out (from the booth's answer), joining only after a try-out, the try-out's three spots, joining, the crest pin,
# the first quest end to end (its thing waits in another quarter, handed in at the booth), switching (your points stay
# with the faction you won them for), going solo, points for doing your faction's kind of thing, the race on the
# Leaderboard, the parade and the gold pin for the faction on top, saving and loading, a new game, and no spoilers.
#
#   python tools/quiet_run.py -- <godot> --headless --path "Godot Project/my-world" --script res://tools/test_factions.gd
#
# Your own save and settings are put aside and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.factions_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.factions_backup.cfg"
const SCHOOL := "res://scenes/school/school.tscn"

var failures := 0
var game: Node
var factions: Node
var quests: Node
var dialogue: Node


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(900.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _go(path: String) -> Node3D:
	var was := current_scene
	change_scene_to_file(path)
	for i in 300:
		await process_frame
		if current_scene != null and current_scene != was and current_scene.is_inside_tree():
			break
	await _frames(8)
	await _physics(4)
	return current_scene as Node3D


func _run() -> void:
	for pair in [[SAVE, BACKUP], [SETTINGS, SETTINGS_BACKUP]]:
		if FileAccess.file_exists(pair[0]) and not FileAccess.file_exists(pair[1]):
			DirAccess.copy_absolute(pair[0], pair[1])
	game = root.get_node("Game")
	factions = root.get_node("Factions")
	quests = root.get_node("Quests")
	dialogue = root.get_node("Dialogue")
	var settings := root.get_node("Settings")
	settings.tips = false
	settings.no_damage = true
	game._resume = {}
	game.pending_message = ""
	game.riding = false
	game.hold_saves = true
	root.get_node("Clock").set("pulls_home", false)
	root.get_node("Quarters").counting = false
	quests.reset()
	factions.reset()

	# --- Before The First Night's done: no fair ---
	quests.state["first_night"] = {"step": 1, "since_day": 1, "done": false}
	var school := await _go(SCHOOL)
	check(school.get_node_or_null("Recruiting Fair") == null, "no Recruiting Fair before The First Night's done")
	check(school.find_children("Tryout *", "", false, false).is_empty(), "...and no try-out spots")

	# --- The fair ---
	quests.state["first_night"] = {"step": 99, "since_day": 1, "done": true}
	dialogue.flags.erase("factions_heard")
	school = await _go(SCHOOL)
	var fair := school.get_node_or_null("Recruiting Fair")
	check(fair != null, "the Recruiting Fair is up at school once The First Night's done")
	if fair == null:
		_finish()
		return
	check(dialogue.flags.has("factions_heard"), "...with a hint the first time you come in")
	for id in factions.ORDER:
		var b: Node3D = fair.booths.get(id)
		check(b != null and b.find_child("Model", true, false) != null, "%s have a booth (a baked stall)" % factions.faction_name(id))
		check(b != null and b.find_child("Booth Crest", true, false) != null and b.find_children("*Flag*", "", true, false).size() == 2,
			"...with their crest and two flags")
		var who: Dictionary = fair.LEADERS[id]
		var l: Node3D = fair.leaders.get(id)
		check(l != null and l.find_child("AnimationPlayer", true, false) != null,
			"%s stands by the booth, with the friends' moves" % who.name)
		if l and b:
			var stall := b.find_child("Booth %s Stall" % id.capitalize(), true, false) as Node3D
			check(stall == null or l.global_position.distance_to(stall.global_position) > 1.8, "...in front of the stall, not inside it")
	check(fair.leaders.has("noon") and (fair.leaders["noon"] as Node).get_node_or_null("Skateboard") != null,
		"Blaze waits on his skateboard")
	check(fair._glows.size() >= 3, "Nyx's star and the fireflies' tails glow (%d glowing parts)" % fair._glows.size())
	check(fair.find_child("Kid Dusk 1", true, false) != null and fair.find_child("Kid Midnight 2", true, false) != null,
		"the firefly kid and the moth kids hang about their booths")
	check(fair.find_child("Leaderboard", true, false) != null and fair.board_label.text.contains("WHO'S WINNING"),
		"the Leaderboard stands at the foot of the steps")
	var space := school.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.6
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.collide_with_areas = false
	for id in factions.ORDER:
		var spots: Array = factions.TRYOUTS[id].spots
		for k in 3:
			var s := school.get_node_or_null("Tryout %s %d" % [id.capitalize(), k + 1]) as Node3D
			check(s != null, "%s try-out spot %d is in" % [factions.faction_name(id), k + 1])
			if s == null:
				continue
			var hint: Vector3 = spots[k]
			check(absf(s.global_position.y - hint.y) < 1.3, "...on the floor there (%.1f, wanted about %.1f)" % [s.global_position.y, hint.y])
			sq.transform = Transform3D(Basis(), s.global_position + Vector3(0, 1.05, 0))
			var hits := space.intersect_shape(sq, 4)
			var what := ", ".join(hits.map(func(h) -> String: return str((h.collider as Node).get_path()).get_slice("/", 4) + "/" + str((h.collider as Node).get_parent().name)))
			check(hits.is_empty(), "...with room to stand%s" % ("" if hits.is_empty() else " (in: %s)" % what))
	for id in factions.ORDER:
		for k2 in 3:
			for b2 in factions.ORDER:
				var bt: Node3D = fair.booths[b2]
				var spot := school.get_node_or_null("Tryout %s %d" % [id.capitalize(), k2 + 1]) as Node3D
				if spot and (bt.get_node("Booth Spot") as Node3D).global_position.distance_to(spot.global_position) < 3.0:
					check(false, "a try-out spot is too close to a booth")

	# --- Try out ---
	var first: Array = fair.lines_for("dawn")
	check(first.size() == 2 and first[1] is Dictionary and first[1].has("choice"), "a booth offers a try-out, or not now")
	factions.join("dawn")
	check(factions.member == "", "you can't join before you've tried out")
	dialogue.set_flag("faction_try_dawn")
	await _frames(2)
	check(quests.is_started("tryout_dawn") and not dialogue.flags.has("faction_try_dawn"), "answering yes starts the try-out")
	check(str(fair.lines_for("dawn")[0]).contains("try-out"), "...and the booth asks how it's going")
	for k in 3:
		var s = school.get_node("Tryout Dawn %d" % (k + 1))
		check(s.is_open(), "try-out spot %d is open" % (k + 1))
		s.use()
		quests.check()
	await _frames(2)
	check(factions.tried("dawn") and factions.points_for("dawn") == factions.TRYOUT_POINTS, "three spots finish the try-out (+1 for them)")
	check(fair.lines_for("dawn")[0].contains("join"), "...then the booth asks you to join")

	# --- Join, the pin, the first quest ---
	dialogue.set_flag("faction_join_dawn")
	await _frames(2)
	check(factions.member == "dawn" and not dialogue.flags.has("faction_join_dawn"), "answering yes joins the Daybreakers")
	check(quests.is_started("faction_dawn_gift"), "...and gives their first quest")
	var player := school.find_child("Player", true, false)
	await _frames(4)
	var pin := player.find_child("Faction Pin", true, false) if player else null
	check(pin != null, "you wear their crest pin")
	var lv := await _go("res://scenes/quarters/midnight.tscn")
	var gift := lv.find_child("Gift Spot Dawn", true, false)
	check(gift != null and gift.is_open(), "the falling star waits by the Midnight Faction Board")
	check(lv.find_child("Gift Spot Midnight", true, false) == null, "...and the Moonwatch's own thing isn't there (it's in Dawn)")
	if gift:
		gift.use()
		quests.check()
	await _frames(2)
	check(quests.on_step("faction_dawn_gift", "give"), "taking it moves the quest on")
	school = await _go(SCHOOL)
	fair = school.get_node("Recruiting Fair")
	player = school.find_child("Player", true, false)
	var thanks: Array = fair.lines_for("dawn")
	quests.check()
	await _frames(2)
	check(str(thanks[0]).contains("brought") and quests.is_done("faction_dawn_gift"), "handing it in at the booth finishes it")
	check(factions.points_for("dawn") == factions.TRYOUT_POINTS + factions.GIFT_POINTS, "...for 3 more points (%d)" % factions.points_for("dawn"))
	check(factions.rank("dawn") == 1, "...which makes you a Regular")

	# --- Switching, going solo ---
	dialogue.set_flag("faction_try_noon")
	for k in 3:
		dialogue.set_flag("tryout_noon_%d" % (k + 1))
	quests.check()
	await _frames(2)
	check(str(fair.lines_for("noon")[0]).contains("switch"), "another faction asks if you'd switch")
	dialogue.set_flag("faction_join_noon")
	await _frames(2)
	check(factions.member == "noon" and factions.points_for("dawn") == 4, "you can switch, and your points stay with who you won them for")
	dialogue.set_flag("faction_leave")
	await _frames(2)
	check(factions.member == "" and not dialogue.flags.has("faction_leave"), "you can go solo")
	await _frames(4)
	check(player.find_child("Faction Pin", true, false) == null, "...and the pin comes off")
	factions.join("noon")

	# --- Points for your kind of thing ---
	var before: int = factions.points_for("noon")
	var requests := root.get_node("Requests")
	requests.note("grind", 12.0)
	check(factions.points_for("noon") == before + 1, "a long grind wins the Highsun Crew a point")
	requests.note("grind", 12.0)
	check(factions.points_for("noon") == before + 1, "...but not twice in a row straight away")
	requests.note("watch", 1.0)
	requests.note("grind", 3.0)
	check(factions.points_for("noon") == before + 1, "...and not for someone else's thing, or a short grind")

	# --- The race and the parade ---
	var top: String = factions.on_top()
	check(fair.parade_for == top, "the parade's for the faction on top (%s)" % top)
	var parade := fair.get_node_or_null("Parade")
	check(parade != null and parade.find_children("Parade Flag*", "", false, false).size() == fair.parade_spots().size(),
		"...their banners all round the school (%d)" % fair.parade_spots().size())
	var other := "midnight" if top != "midnight" else "dusk"
	factions.add_points(other, 40)
	await _frames(2)
	check(factions.on_top() == other and fair.parade_for == other, "a faction that pulls ahead takes over the parade")
	check(fair.board_label.text.find(factions.faction_name(other)) < fair.board_label.text.find(factions.faction_name("dawn")),
		"the Leaderboard puts them first")
	factions.add_points("noon", 40)
	await _frames(4)
	check(factions.on_top() == "noon", "yours can take the top too")
	pin = player.find_child("Faction Pin", true, false)
	var gold := false
	if pin:
		for m in pin.find_children("*", "MeshInstance3D", true, false):
			var mat := (m as MeshInstance3D).material_override as StandardMaterial3D
			if mat and mat.albedo_color.is_equal_approx(Color(1.0, 0.82, 0.3)):
				gold = true
	check(gold, "...and then your pin turns gold")

	# --- Saving ---
	var saved: Dictionary = factions.save_data()
	factions.reset()
	factions.load_data(saved)
	check(factions.member == "noon" and factions.points_for("dawn") == 4, "saved and loaded")
	game.hold_saves = false
	game.save_game()
	game.hold_saves = true
	var sj = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	check(sj is Dictionary and str(sj.get("factions", {}).get("member", "")) == "noon", "...in the game's save")
	factions.reset()
	game.load_game()
	check(factions.member == "noon", "...and loaded back with it")
	game._reset_state()
	check(factions.member == "" and factions.points.is_empty(), "a new game starts with no faction")

	# --- No spoilers, short lines ---
	var all_text: Array = [fair.board_text()]
	for id in factions.ORDER:
		all_text.append(str(factions.TRYOUTS[id].task))
		for l in fair.lines_for(id):
			all_text.append(str(l))
	for t in all_text:
		check(not str(t).to_lower().contains("chaos"), "no spoilers: %s" % str(t).left(40))
	_finish()


func _release() -> void:
	for a in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(a)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _finish() -> void:
	_release()
	root.get_node("Settings").no_damage = false
	for pair in [[SAVE, BACKUP], [SETTINGS, SETTINGS_BACKUP]]:
		if FileAccess.file_exists(pair[1]):
			DirAccess.copy_absolute(pair[1], pair[0])
			DirAccess.remove_absolute(pair[1])
		elif pair[0] != SETTINGS:
			DirAccess.remove_absolute(pair[0])
	print("RESULT %s (%d failed)" % ["PASSED" if failures == 0 else "FAILED", failures])
	quit(1 if failures else 0)
