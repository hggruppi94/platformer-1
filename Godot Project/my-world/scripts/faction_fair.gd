extends Node3D

# The Recruiting Fair in the castle school's festival bowl (scripts/factions.gd puts it in once The First Night's done):
# a booth for each faction in a row in front of the stage, in their colours with their crest over it and their flags
# either side, and the Leaderboard at the foot of the steps, so you see it first coming down from the quad. Everything
# is a baked model we already have (market stalls, the request board, Skyreach's prayer flags, tinted) or glow (the
# crests), so nothing new needs baking. Talking to a booth: try out, join, switch, go solo, or hand in their quest.

const QL := preload("res://scripts/quarter_level.gd")
const CROSSING := preload("res://scripts/crossing.gd")
const USE_SPOT := preload("res://scripts/use_spot.gd")

const BOWL_Y := -1.8                                  # the bowl's lawn (tools/build_school.gd BOWL_Y)
const ROW_Z := 45.5                                   # the booths, in a row across the bowl...
const ROW_X := [47.0, 53.0, 59.0, 65.0]               # ...west to east, in Factions.ORDER
const FACING := PI                                    # their fronts look north, up the steps to the quad
const BOARD_AT := Vector3(56, BOWL_Y, 37.5)           # the Leaderboard, at the foot of the steps
const STALLS := {"dawn": "market_stall_flowers", "noon": "market_stall_toys", "dusk": "market_stall_records",
	"midnight": "market_stall_crystals"}

var board_label: Label3D
var booths := {}                                      # faction id -> its booth's Node3D (for tests)
var parade_for := ""                                  # whose parade is up now (the faction on top of the board)


func _ready() -> void:
	for k in Factions.ORDER.size():
		_booth(str(Factions.ORDER[k]), Vector3(ROW_X[k], BOWL_Y, ROW_Z))
	_board()
	Factions.changed.connect(_refresh)
	Quests.changed.connect(func(_id: String) -> void: _refresh())
	_refresh()


func _prop(path: String, n: String, at: Vector3, yaw: float, height: float, tint := Color(0, 0, 0, 0), solid := true) -> Node3D:
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var holder := Node3D.new()
	holder.name = n
	add_child(holder)
	holder.position = at
	holder.rotation.y = yaw
	var m := ps.instantiate() as Node3D
	m.name = "Model"
	holder.add_child(m)
	var b := QL.bounds_of(m)
	if height > 0.0 and b.size.y > 0.01:
		m.scale = Vector3.ONE * (height / b.size.y)
		b = QL.bounds_of(m)
	m.position.y -= b.position.y
	if tint.a > 0.0:
		QL._tint(m, tint)
	if solid:
		var body := StaticBody3D.new()
		body.name = "Body"
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var nb := QL.bounds_of(m)
		bs.size = (nb.size * Vector3(0.85, 1.0, 0.85)).max(Vector3(0.3, 0.3, 0.3))
		cs.shape = bs
		cs.position = nb.get_center() + Vector3(0, m.position.y, 0)
		body.add_child(cs)
		holder.add_child(body)
	return holder


func _booth(id: String, at: Vector3) -> void:
	var q := Factions.info(id)
	var b := Node3D.new()
	b.name = "Booth %s" % id.capitalize()
	add_child(b)
	booths[id] = b
	var stall := _prop("res://models/props/void_town/%s.glb" % STALLS[id], "Booth %s Stall" % id.capitalize(), at,
		FACING, 3.2)
	if stall:
		stall.reparent(b)
	var front := Vector3(sin(FACING), 0, cos(FACING))
	var side := Vector3(front.z, 0, -front.x)
	for s in [-1.0, 1.0]:
		var f := _prop("res://models/props/skyreach/prayer_flag.glb", "Booth %s Flag %s" % [id.capitalize(), "West" if s < 0.0 else "East"],
			at + side * 2.3 * s - front * 0.9, FACING, 2.4, q.colour if s < 0.0 else q.trim, false)
		if f:
			f.reparent(b)
	var crest := CROSSING.crest_model(str(q.crest), q.glow)
	crest.name = "Booth Crest"
	crest.scale = Vector3.ONE * 0.4
	crest.position = at + Vector3(0, 4.6, 0)
	crest.rotation.y = FACING
	b.add_child(crest)
	var name_label := Label3D.new()
	name_label.name = "Booth Name"
	name_label.text = str(q.faction).to_upper()
	name_label.font_size = 64
	name_label.pixel_size = 0.006
	name_label.outline_size = 12
	name_label.modulate = q.trim
	name_label.outline_modulate = Color(0.12, 0.08, 0.2)
	name_label.position = at + Vector3(0, 3.7, 0) + front * 0.9
	name_label.rotation.y = FACING
	b.add_child(name_label)
	var lamp := OmniLight3D.new()
	lamp.light_color = q.glow
	lamp.light_energy = 1.2
	lamp.omni_range = 6.0
	lamp.position = at + Vector3(0, 3.0, 0) + front * 1.5
	b.add_child(lamp)
	var spot := USE_SPOT.make(at + front * 2.2, func() -> String: return "talk to %s" % Factions.faction_name(id),
		_talk.bind(id), 2.4, 2.4)
	spot.name = "Booth Spot"
	b.add_child(spot)


func _board() -> void:
	var b := _prop("res://models/props/void_town/request_board.glb", "Leaderboard", BOARD_AT, FACING, 3.2)
	var front := Vector3(sin(FACING), 0, cos(FACING))
	board_label = Label3D.new()
	board_label.name = "Leaderboard Text"
	board_label.pixel_size = 0.005
	board_label.font_size = 26
	board_label.outline_size = 8
	board_label.double_sided = false
	board_label.width = 520
	board_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board_label.position = BOARD_AT + Vector3(0, 2.2, 0) + front * 0.6
	board_label.rotation.y = FACING
	add_child(board_label)
	var spot := USE_SPOT.make(BOARD_AT + front * 1.6, func() -> String: return "read the Leaderboard", _read_board,
		2.4, 2.4)
	spot.name = "Leaderboard Spot"
	add_child(spot)
	if b:
		b.name = "Leaderboard"


func board_text() -> String:
	var lines: Array[String] = ["WHO'S WINNING", ""]
	var place := 1
	for id in Factions.standings():
		var mark := "  ← you" if id == Factions.member else ""
		lines.append("%d. %s  %d%s" % [place, Factions.faction_name(id), Factions.score(id), mark])
		place += 1
	return "\n".join(lines)


func _refresh() -> void:
	if board_label:
		board_label.text = board_text()
	if Factions.on_top() != parade_for:
		_parade()


# -----------------------------------------------------------------------------
# The parade (Hayden, 4 Dec 2026, picked "A parade and a gold crest"): the faction on top of the board has its
# banners all over the school (lantern posts topped with its glowing crest), along the top of the steps down to the bowl and in a ring round the fountain out front,
# with its crest big over the stage. When another faction takes the top, the banners change to theirs. If it's yours,
# there's confetti, and your pin turns gold (Factions.pin_on()). Nobody loses anything for not being on top.
# -----------------------------------------------------------------------------
const PARADE_STEPS := [40.0, 72.0, 4.0, 25.6]         # along the steps' top edge: x from, x to, every, at z
const PARADE_RING := [Vector3(0, 0, 32), 11.0, 10]     # round the forecourt's fountain: centre, radius, how many


func parade_spots() -> Array:
	var out: Array = []
	var x: float = PARADE_STEPS[0]
	while x <= PARADE_STEPS[1] + 0.01:
		out.append(Vector3(x, 0, PARADE_STEPS[3]))
		x += float(PARADE_STEPS[2])
	var c: Vector3 = PARADE_RING[0]
	for k in int(PARADE_RING[2]):
		var a := TAU * k / float(PARADE_RING[2])
		out.append(c + Vector3(sin(a), 0, cos(a)) * float(PARADE_RING[1]))
	return out


func _parade() -> void:
	var old := get_node_or_null("Parade")
	if old:
		old.free()
	var was := parade_for
	parade_for = Factions.on_top()
	var q := Factions.info(parade_for)
	var p := Node3D.new()
	p.name = "Parade"
	add_child(p)
	var scene := get_tree().current_scene as Node3D
	var k := 0
	for at: Vector3 in parade_spots():
		var g: Vector3 = Factions.ground_near(scene, at) if scene else at
		# A lantern post (baked) with the faction's crest glowing on top, in their two colours by turns
		var f := _prop("res://models/props/void_town/lantern_post.glb", "Parade Flag %d" % k, g, FACING, 3.4, Color(0, 0, 0, 0),
			false)
		if f:
			f.reparent(p)
			var c := CROSSING.crest_model(str(q.crest), q.glow if k % 2 == 0 else q.trim)
			c.name = "Parade Crest %d" % k
			c.scale = Vector3.ONE * 0.2
			c.position = Vector3(0, 4.0, 0)
			f.add_child(c)
		k += 1
	var crest := CROSSING.crest_model(str(q.crest), q.glow)
	crest.name = "Parade Crest"
	crest.scale = Vector3.ONE * 0.9
	crest.position = Vector3(56, BOWL_Y + 9.5, 55.4)
	crest.rotation.y = FACING
	p.add_child(crest)
	if was != "" and parade_for == Factions.member and is_inside_tree():
		Game.message("%s are top! Parade time!" % Factions.faction_name(parade_for))
		for c in [q.colour, q.trim, q.glow]:
			Fx.burst(self, Vector3(56, BOWL_Y + 4.0, 40), c, 16, 0.08, 4.0, -4.0, 1.4)
		Game.equipment_changed.emit()             # (the pin turns gold)


func _read_board() -> void:
	var s: Array = Factions.standings()
	var spot := get_node_or_null("Leaderboard Spot")
	Dialogue.say(spot, "Leaderboard", ["Top: %s!" % Factions.faction_name(s[0]),
		"Then %s, %s and %s." % [Factions.faction_name(s[1]), Factions.faction_name(s[2]), Factions.faction_name(s[3])]],
		"faction_board")


# -----------------------------------------------------------------------------
# What a booth says (3 short lines at most: Hayden wants less reading)
# -----------------------------------------------------------------------------
func lines_for(id: String) -> Array:
	var q := Factions.info(id)
	var task := str(Factions.TRYOUTS[id].task)
	var gift := Factions.gift_quest(id)
	if Quests.on_step(gift, "give"):
		Dialogue.set_flag("fq_%s_given" % id)
		return ["You brought it! Thank you, {player}!"]
	if Factions.trying(id):
		return ["How's the try-out going?", task]
	if not Factions.tried(id):
		return [str(q.about), {"choice": [
			{"text": "Can I try out?", "set": "faction_try_%s" % id, "lines": [task]},
			{"text": "Not now.", "lines": ["Any time!"]}]}]
	if Factions.member == id:
		var place: int = Factions.standings().find(id) + 1
		return ["Hey, %s {player}!" % Factions.rank_name(id).to_lower(), "We're number %d on the board." % place,
			{"choice": [{"text": "Bye!", "lines": []},
				{"text": "I'll go solo for now.", "set": "faction_leave", "lines": ["Okay! Come back any time."]}]}]
	if Factions.member == "":
		return ["You did great! Want to join us?", {"choice": [
			{"text": "Yes! I'm in!", "set": "faction_join_%s" % id, "lines": ["Welcome! Here's your pin!"]},
			{"text": "Not yet.", "lines": ["That's okay! Any time."]}]}]
	return ["Fancy switching to us?", {"choice": [
		{"text": "Okay, I'll switch!", "set": "faction_join_%s" % id, "lines": ["Yay! Here's your pin!"]},
		{"text": "No thanks.", "lines": ["No hard feelings!"]}]}]


func _talk(id: String) -> void:
	var spot := (booths[id] as Node).get_node_or_null("Booth Spot")
	Dialogue.say(spot, Factions.faction_name(id), lines_for(id), "faction_%s" % id)
