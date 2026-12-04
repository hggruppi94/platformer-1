extends Node

# Autoload "Factions": the hero factions at the castle school (plan item 29, Hayden 8 Nov 2026: "rival factions that
# compete to win the best heroes, tied to the school"; Hayden 4 Dec 2026: "we also need to work on getting the school
# faction system going"). The factions are the four clock quarters' (scripts/quarters.gd): the Daybreakers (Dawn), the
# Highsun Crew (Noon), the Lanternlight (Dusk) and the Moonwatch (Midnight).
#
# How it goes:
#   - Once The First Night's done (Quarters.open()), they set up a Recruiting Fair in the school's festival bowl
#     (scripts/faction_fair.gd): a booth each and a board of who's winning.
#   - Each booth offers a try-out (quests/tryout_<id>.json): three things to do round the campus, in that faction's
#     style (water the flowers, grab the sun flags, find the hidden moons, light the lanterns). The spots are put in
#     here, as quest spots (scripts/quest_spot.gd), so they get map stars by themselves.
#   - After its try-out you can join that faction, switch to it later, or go solo. Saying no is always fine and never
#     costs anything: points you won for a faction stay theirs, whoever you're with now.
#   - Joining pins their crest on your chest (pin_on(), from the player) and gives their first quest
#     (quests/faction_<id>_gift.json): fetch a thing from ANOTHER quarter's hour (dawn dew, a falling star, a lantern
#     flame, a sun-baked crystal), so you walk to the hour you need and the rivals learn they need each other.
#   - While you're in a faction, doing its kind of thing wins it points: Daybreakers help (harvest, deliveries),
#     Highsun play (grinds, popping Gloops), Moonwatch find (lost watches, dizzy Crocodillos), Lanternlight listen
#     (finishing a chat with someone). The other kids win points too, as you play, so it's a race.
#
# The way we keep score follows the usual open-source faction managers (S3OPS/MiddleEarthRPG faction_manager.gd,
# DMG-Workshop faction_reputation_system.gd: points per faction, tiers, a signal when the tier changes), with one change
# for a kids' game: points only ever go up. There's no hostile tier and nothing is taken away.
#
# Saved as "factions" in the save (scripts/game.gd).

signal changed
signal rank_up(id: String, rank: int)

const SCHOOL := "res://scenes/school/school.tscn"
const FAIR := preload("res://scripts/faction_fair.gd")
const QUEST_SPOT := preload("res://scripts/quest_spot.gd")
const CROSSING := preload("res://scripts/crossing.gd")
const PIN := "Clothes pin"            # the pin's holder on the chest bone (Clothes._fix names it "Clothes pin chest")

# The order on the fair's row of booths, west to east
const ORDER := ["dawn", "noon", "dusk", "midnight"]

# Each try-out: what the booth says it is, the prompt at each spot, and where the three spots are in the school's
# grounds ([x, y, z]: y is roughly the floor there, the ground is found under it). Checked reachable by
# tools/test_factions.gd.
const TRYOUTS := {
	"dawn": {"task": "Water three flower beds for us!", "action": "water the flowers",
		"spots": [Vector3(-10, 0, 41), Vector3(-7, 0, 27), Vector3(7, 0, 27)]},
	"noon": {"task": "Grab our three sun flags. Up high!", "action": "grab the sun flag",
		"spots": [Vector3(56, -0.8, 51.5), Vector3(16, 18, 7), Vector3(-10, 18, 11)]},
	"midnight": {"task": "Find our three hidden moons.", "action": "pick up the moon",
		"spots": [Vector3(-46.8, 0, 41.7), Vector3(-8, -6, -11), Vector3(30, 0, -33)]},
	"dusk": {"task": "Light our three lanterns!", "action": "light the lantern",
		"spots": [Vector3(-50, 0, -17), Vector3(-56, 0, 17), Vector3(69, -1.8, 50)]},
}
# Each faction's first quest: what they want, and the quarter it comes from
const GIFTS := {
	"midnight": {"thing": "dawn dew", "from": "dawn"},
	"dawn": {"thing": "a falling star", "from": "midnight"},
	"noon": {"thing": "a lantern flame", "from": "dusk"},
	"dusk": {"thing": "a sun-baked crystal", "from": "noon"},
}
# What wins each faction points while you're with them (Requests.noted kinds, plus "chat" for a finished
# conversation), and the smallest amount that counts (a grind of 8 m or more)
const LIKES := {
	"dawn": {"harvest": 1.0, "deliver": 1.0},
	"noon": {"grind": 8.0, "gloop": 1.0},
	"midnight": {"watch": 1.0, "crocodillo": 1.0},
	"dusk": {"chat": 1.0},
}
const LIKE_GAP := 8.0                 # seconds between two points for the same kind of thing (no farming one Gloop pit)
const TRYOUT_POINTS := 1
const GIFT_POINTS := 3
# Ranks in your faction, by the points you've won for it
const RANK_POINTS := [0, 3, 8, 15]
const RANK_NAMES := ["Rookie", "Regular", "Star", "Legend"]
# The leaderboard: where each faction starts, and how fast the other kids win points for it as you play (per point
# you win anywhere). Close, so it's a race, and yours pulls ahead when you help.
const START_SCORE := {"dawn": 12, "noon": 14, "dusk": 11, "midnight": 10}
const RIVAL_PACE := {"dawn": 0.55, "noon": 0.6, "dusk": 0.5, "midnight": 0.45}
const YOUR_WEIGHT := 2                # each point you win counts twice on the board (you're a hero, after all)

var member := ""                      # the faction you're in, "" for solo
var points := {}                      # faction id -> points you've won for it (never goes down)
var _last_like := {}                  # kind -> Time ticks of the last point for it


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Dialogue.flag_set.connect(_on_flag)
	Dialogue.finished.connect(_on_chat)
	Requests.noted.connect(_on_noted)
	Quests.changed.connect(_on_quest)
	get_tree().scene_changed.connect(_on_scene_changed)
	_on_scene_changed.call_deferred()


func open() -> bool:
	return Quarters.open()


func info(id: String) -> Dictionary:
	return Quarters.info(id)


func faction_name(id: String) -> String:
	return str(info(id).get("faction", id)).capitalize()


# -----------------------------------------------------------------------------
# Try-outs, joining, switching, going solo
# -----------------------------------------------------------------------------
func tryout_quest(id: String) -> String:
	return "tryout_" + id


func gift_quest(id: String) -> String:
	return "faction_%s_gift" % id


func tried(id: String) -> bool:
	return Quests.is_done(tryout_quest(id))


func trying(id: String) -> bool:
	return Quests.is_started(tryout_quest(id)) and not tried(id)


func start_tryout(id: String) -> void:
	if not Quests.is_started(tryout_quest(id)):
		Dialogue.set_flag("tryout_%s_start" % id)
		Quests.check()


func can_join(id: String) -> bool:
	return tried(id) and member != id


func join(id: String) -> void:
	if not can_join(id):
		return
	var was := member
	member = id
	if not Quests.is_started(gift_quest(id)):
		Dialogue.set_flag("fq_%s_start" % id)
		Quests.check()
	Game.message("You're with %s now!" % faction_name(id) if was == "" else "You switched to %s!" % faction_name(id))
	Audio.play("level_up", -4.0)
	Game.equipment_changed.emit()                  # (the crest pin: pin_on())
	changed.emit()
	Game.save_game()


func leave() -> void:
	if member == "":
		return
	member = ""
	Game.message("You're solo for now. Any booth will have you back!")
	Game.equipment_changed.emit()
	changed.emit()
	Game.save_game()


func _on_flag(flag: String) -> void:
	# The booths' answers set these (scripts/faction_fair.gd): they're asks, not facts, so they don't stay set
	if flag.begins_with("faction_join_"):
		Dialogue.flags.erase(flag)
		join(flag.trim_prefix("faction_join_"))
	elif flag == "faction_leave":
		Dialogue.flags.erase(flag)
		leave()
	elif flag.begins_with("faction_try_"):
		Dialogue.flags.erase(flag)
		start_tryout(flag.trim_prefix("faction_try_"))


func _on_quest(quest_id: String) -> void:
	for id in ORDER:
		if quest_id == tryout_quest(id) and tried(id) and not Dialogue.flags.has("tryout_%s_paid" % id):
			Dialogue.flags["tryout_%s_paid" % id] = true
			add_points(id, TRYOUT_POINTS)
		elif quest_id == gift_quest(id) and Quests.is_done(quest_id) and not Dialogue.flags.has("fq_%s_paid" % id):
			Dialogue.flags["fq_%s_paid" % id] = true
			add_points(id, GIFT_POINTS)


# -----------------------------------------------------------------------------
# Points, ranks and the race
# -----------------------------------------------------------------------------
func add_points(id: String, n: int) -> void:
	if n <= 0 or not id in ORDER:
		return
	var before := rank(id)
	var top := on_top()
	points[id] = int(points.get(id, 0)) + n
	if on_top() != top and member != "":
		Game.equipment_changed.emit()              # (the pin turns gold, or back, when yours takes or loses the top)
	if rank(id) > before:
		rank_up.emit(id, rank(id))
		if id == member:
			Game.message("You're a %s of %s now!" % [RANK_NAMES[rank(id)], faction_name(id)])
	changed.emit()


func points_for(id: String) -> int:
	return int(points.get(id, 0))


func total_points() -> int:
	var t := 0
	for id in ORDER:
		t += points_for(id)
	return t


func rank(id: String) -> int:
	var p := points_for(id)
	var r := 0
	for k in RANK_POINTS.size():
		if p >= RANK_POINTS[k]:
			r = k
	return r


func rank_name(id: String) -> String:
	return RANK_NAMES[rank(id)]


func score(id: String) -> int:
	# On the board: where they started, what the other kids have won for them as you've played, and what you've won
	return int(START_SCORE[id]) + int(floor(total_points() * float(RIVAL_PACE[id]))) + points_for(id) * YOUR_WEIGHT


func standings() -> Array:
	# Faction ids, top of the board first (a tie goes to the one that started higher)
	var ids: Array = ORDER.duplicate()
	ids.sort_custom(func(a, b) -> bool:
		return score(a) > score(b) or score(a) == score(b) and int(START_SCORE[a]) > int(START_SCORE[b]))
	return ids


func on_top() -> String:
	return str(standings()[0])


func _on_noted(kind: String, amount: float, _how: String) -> void:
	_like(kind, amount)


func _on_chat(id: String) -> void:
	# Finishing a conversation with someone (not a booth, a board or a sign) is listening to their story
	if id != "" and not id.begins_with("faction"):
		_like("chat", 1.0)


func _like(kind: String, amount: float) -> void:
	if member == "" or not LIKES[member].has(kind) or amount < float(LIKES[member][kind]):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last_like.get(kind, -1000.0)) < LIKE_GAP:
		return
	_last_like[kind] = now
	add_points(member, 1)


# -----------------------------------------------------------------------------
# The fair at school, the try-out spots, the gift spots in the quarters
# -----------------------------------------------------------------------------
func _on_scene_changed() -> void:
	var scene := get_tree().current_scene as Node3D
	if scene == null or scene.scene_file_path != SCHOOL or not open():
		return
	if scene.get_node_or_null("Recruiting Fair") == null:
		var fair = FAIR.new()
		fair.name = "Recruiting Fair"
		scene.add_child(fair)
	_place_tryouts(scene)
	if not Dialogue.flags.has("factions_heard"):
		Dialogue.flags["factions_heard"] = true
		Game.message("Banners are up in the festival bowl!")     # (a hint, nothing more: no spoilers)


static func ground_near(scene: Node3D, at: Vector3) -> Vector3:
	# The floor under a spot: a short ray down from just above where it should be, so a roof or a ceiling over it (or
	# the floor above, for the spots below) isn't mistaken for it
	var space := scene.get_world_3d().direct_space_state
	var from := at + Vector3(0, 2.5, 0)
	var q := PhysicsRayQueryParameters3D.create(from, at + Vector3(0, -3.0, 0))
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	return hit.position if hit else at


func _place_tryouts(scene: Node3D) -> void:
	for id in ORDER:
		var t: Dictionary = TRYOUTS[id]
		for k in 3:
			var n := "Tryout %s %d" % [id.capitalize(), k + 1]
			if scene.get_node_or_null(n):
				continue
			var s = QUEST_SPOT.new()
			s.name = n
			s.quest = tryout_quest(id)
			s.step = "try"
			s.flag = "tryout_%s_%d" % [id, k + 1]
			s.action = str(t.action)
			s.done_message = "%d of 3!" % (k + 1)
			s.add_child(_token(id, "Before", false))
			s.add_child(_token(id, "Done", true))
			scene.add_child(s)
			s.global_position = ground_near(scene, t.spots[k])


func _token(id: String, n: String, done: bool) -> Node3D:
	# What's at a try-out spot, in the faction's colours: a little crest floating over a post while it waits; once
	# it's done, the crest stays, lit up (glows stay crisp, never baked)
	var q := info(id)
	var root := Node3D.new()
	root.name = n
	var c := CROSSING.crest_model(str(q.crest), q.glow if done else q.colour)
	c.scale = Vector3.ONE * (0.3 if done else 0.26)
	c.position.y = 1.8
	root.add_child(c)
	return root


func dress_quarter(level: Node3D, quarter_id: String, at: Vector3) -> void:
	# A quarter's level (scripts/quarter_level.gd) calls this by its Faction Board: the thing another faction's first
	# quest wants, waiting there (only while that quest's on that step)
	for fid in GIFTS:
		if str(GIFTS[fid].from) != quarter_id:
			continue
		var s = QUEST_SPOT.new()
		s.name = "Gift Spot %s" % fid.capitalize()
		s.quest = gift_quest(fid)
		s.step = "get"
		s.flag = "fq_%s_got" % fid
		s.action = "take %s" % str(GIFTS[fid].thing)
		s.done_message = "Got %s! Take it to the booth." % str(GIFTS[fid].thing)
		var glow := MeshInstance3D.new()
		glow.name = "Before"
		var ball := SphereMesh.new()
		ball.radius = 0.3
		ball.height = 0.6
		glow.mesh = ball
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = info(quarter_id).glow
		glow.material_override = m
		glow.position.y = 1.2
		s.add_child(glow)
		s.position = at
		level.add_child(s)


# -----------------------------------------------------------------------------
# The crest pin on your chest, while you're in a faction
# -----------------------------------------------------------------------------
func pin_on(model: Node3D) -> void:
	# The player calls this whenever the hero's dressed (scenes/player/player.gd): the pin of the faction you're in,
	# gold while yours is top of the board, or none when you're solo. It's worn like clothes (Clothes._fix, on the
	# chest bone, in Nina's model space: chest about y 0.85, front about z 0.2), so it moves with them.
	if model == null:
		return
	var skel := Clothes._skeleton(model)
	if skel == null:
		return
	for old in skel.find_children(PIN + "*", "BoneAttachment3D", false, false):
		old.free()
	if member == "":
		return
	var q := info(member)
	var crest := CROSSING.crest_model(str(q.crest), Color(1.0, 0.82, 0.3) if on_top() == member else q.glow)
	crest.scale = Vector3.ONE * 0.04
	var pin := Node3D.new()
	pin.name = "Faction Pin"
	pin.add_child(crest)
	pin.position = Vector3(-0.09, 0.86, 0.24)
	Clothes._fix(model, skel, pin, "chest", "pin")


# -----------------------------------------------------------------------------
# Saving
# -----------------------------------------------------------------------------
func save_data() -> Dictionary:
	return {"member": member, "points": points.duplicate()}


func load_data(data: Dictionary) -> void:
	reset()
	var m := str(data.get("member", ""))
	member = m if m in ORDER else ""
	var p = data.get("points", {})
	if p is Dictionary:
		for k in p:
			if str(k) in ORDER:
				points[str(k)] = maxi(int(p[k]), 0)
	changed.emit()


func reset() -> void:
	member = ""
	points.clear()
	_last_like.clear()
	changed.emit()
