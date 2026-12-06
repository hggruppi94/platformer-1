extends SceneTree

# Checks the clock quarters (scripts/quarters.gd, scripts/quarter_level.gd, scripts/crossing.gd, scenes/quarters/) and
# where-you-spend-your-time (scripts/play_map.gd). In the Void: no Crossings before The First Night's done, then four,
# one at each side of the town (Midnight north, Dawn east, Noon south, Dusk west), each on the map, looking back in at
# the town, on flat, dry, open ground, off the paths, races and trees, clear of everything else put in at play time,
# with room to come out in front of it. Each quarter: going in takes you there, standing inside its Crossing facing in;
# its hour's light (Midnight dark under a moon, Noon's sun high, Dawn and Dusk low), its dream sky, its base and places
# (baked models only; the plain surfaces wear baked patches), the Faction Board, really walking in from the Crossing to
# the board, and the way back out putting you in front of its Crossing in the Void. Time in each quarter counted, warmth
# and the hellos, saved and loaded with the game. PlayMap: off in tests unless switched on, a sample counts the square
# you're on, written to its own file and read back, cleared by a new game.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_quarters.gd
#
# Your own save, settings and play map are put aside and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.quarters_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.quarters_backup.cfg"
const PLAY_MAP := "user://play_map.json"
const PLAY_MAP_BACKUP := "user://play_map.quarters_backup.json"
const TOWN := "res://scenes/town/town.tscn"

var failures := 0
var game: Node
var quarters: Node
var bosses: Node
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


func _run() -> void:
	for pair in [[SAVE, BACKUP], [SETTINGS, SETTINGS_BACKUP], [PLAY_MAP, PLAY_MAP_BACKUP]]:
		if FileAccess.file_exists(pair[0]) and not FileAccess.file_exists(pair[1]):
			DirAccess.copy_absolute(pair[0], pair[1])
	game = root.get_node("Game")
	quarters = root.get_node("Quarters")
	bosses = root.get_node("Bosses")
	dialogue = root.get_node("Dialogue")
	var settings := root.get_node("Settings")
	settings.use_layout("classic")
	settings.tips = false
	settings.no_damage = true
	game._resume = {}
	game.pending_message = ""
	game.riding = false
	game.hold_saves = true
	root.get_node("Clock").set("pulls_home", false)
	var quests := root.get_node("Quests")
	quests.reset()
	quarters.reset()
	quarters.counting = false

	# --- Before The First Night's done: nothing ---
	quests.state["first_night"] = {"step": 1, "since_day": 1, "done": false}
	change_scene_to_file(TOWN)
	await _frames(8)
	await _physics(4)
	check(current_scene.find_children("Crossing *", "", false, false).is_empty(), "no Crossings before The First Night's done")
	check(get_nodes_in_group("quarter_stream").is_empty(), "...and no ways into the quarters either")
	var map := root.get_node("TownMap")
	# Before they open the map shows them only as misty lands (Hayden, 5 Dec 2026: "mystery shapes early")
	check(not map.quarters_open() and "quarters" in map.legend_kinds() and map._map_metres() > map._size_m * 1.9,
		"before The First Night's done the map still has room for the quarters, as misty lands")
	check(map.place_name() == "The Void", "...and names none of them")
	map.toggle()
	await _frames(4)
	check(map.is_open(), "the map draws with the misty lands on it")
	map.toggle()
	await _frames(2)

	# --- Open ---
	quests.state["first_night"] = {"step": 99, "since_day": 1, "done": true}
	change_scene_to_file(TOWN)
	await _frames(8)
	await _physics(4)
	var town := current_scene as Node3D
	var space := town.get_world_3d().direct_space_state
	# On the map (Hayden, 5 Dec 2026: "theyre not on the map"): the Void's map widens to fit all four round the town
	check(map.quarters_open() and "quarters" in map.legend_kinds() and map._map_metres() > map._size_m * 1.9,
		"once open the Void's map widens to show the quarters, with its own row in the list")
	var part: Rect2 = map.picture_part()
	for q in map.quarter_marks():
		var mid: Vector2 = map.to_map(Vector3(q.mid.x, 0, q.mid.y))
		var reach: float = q.radius / map._map_metres()
		check(Rect2(0, 0, 1, 1).grow(0.001).encloses(Rect2(mid - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)),
			"the %s fits whole on the map" % q.name)
		check(not part.has_point(mid), "...out past the town's picture")
		check(part.grow(0.01).has_point(map.to_map(Vector3(q.mouth.x, 0, q.mouth.y))), "...its pass starting at the town's edge")
	var zoom_was: float = map.zoom
	map.toggle()
	await _frames(4)
	check(map.is_open(), "the map draws with the quarters on it")
	map.toggle()
	await _frames(2)
	map.zoom = zoom_was
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://routines/places.json"))
	var middle := Vector2(0, -75)
	var dirs := {"midnight": Vector2(0, -1), "dawn": Vector2(1, 0), "noon": Vector2(0, 1), "dusk": Vector2(-1, 0)}
	for id in quarters.ORDER:
		var q: Dictionary = quarters.info(id)
		if id in quarters.SEAMLESS:
			check(town.get_node_or_null("Crossing %s" % str(q.hour)) == null, "the %s quarter has no Crossing: you walk there" % q.hour)
			continue
		var c := town.get_node_or_null("Crossing %s" % str(q.hour)) as Node3D
		check(c != null, "the %s Crossing stands in the Void" % q.hour)
		if c == null:
			continue
		var at: Vector2 = q.gate
		check(c.get("label") == "%s Crossing" % q.hour and c.is_in_group("map_landmarks"), "...on the map")
		check((at - middle).normalized().dot(dirs[id]) > 0.6, "...out at the town's %s side" % ["north", "east", "south", "west"][quarters.ORDER.find(id)])
		var f: Vector2 = q.facing
		check(f.dot((middle - at).normalized()) > 0.3, "...looking back in at the town")
		check(c.find_children("Tower *", "", false, false).size() == 2 and c.get_node_or_null("Banner") != null,
			"...two baked arch towers and the banner")
		c.get_parent().remove_child(c)
		await _physics(2)
		var lo := INF
		var hi := -INF
		for k in 12:
			var a := TAU * k / 12.0
			for r in [0.0, 5.0, 9.0]:
				var g: Vector3 = bosses.ground(town, at.x + cos(a) * r, at.y + sin(a) * r)
				lo = minf(lo, g.y)
				hi = maxf(hi, g.y)
		check(hi - lo < 1.0, "...on flat ground (%.2f m up and down within 9 m)" % (hi - lo))
		var wet := false
		for w in get_nodes_in_group("water"):
			for k in 8:
				var a3 := TAU * k / 8.0
				if w.has_method("covers") and w.covers(at.x + cos(a3) * 10.0, at.y + sin(a3) * 10.0):
					wet = true
		check(not wet, "...and dry")
		var sq := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(16, 6, 16)
		sq.shape = bs
		sq.transform = Transform3D(Basis(), Vector3(at.x, lo + 3.5, at.y))
		sq.collide_with_areas = false
		check(space.intersect_shape(sq, 4).is_empty(), "...with nothing else solid where it stands")
		town.add_child(c)
		await _physics(2)
		var path := INF
		for l in places.links:
			var pa: Array = places.points[l[0]]
			var pb: Array = places.points[l[1]]
			var a2 := Vector2(pa[0], pa[pa.size() - 1])
			var b2 := Vector2(pb[0], pb[pb.size() - 1])
			var kk := 0.0 if a2 == b2 else clampf((at - a2).dot(b2 - a2) / (b2 - a2).length_squared(), 0.0, 1.0)
			path = minf(path, at.distance_to(a2.lerp(b2, kk)))
		check(path > 10.0, "...off the townsfolk's paths (%.1f m)" % path)
		var trees := town.find_child("Trees", true, false) as Node3D
		var tree := INF
		if trees:
			for tp in trees.get("positions"):
				var tg: Vector3 = trees.global_transform * tp
				tree = minf(tree, at.distance_to(Vector2(tg.x, tg.z)))
		check(tree > 9.0, "...with no tree growing through it (nearest %.1f m)" % tree)
		var races := root.get_node("Races")
		var race := INF
		for rid in races.TRACKS:
			var t: Dictionary = races.TRACKS[rid]
			if t.has("points"):
				for p in t.points:
					race = minf(race, at.distance_to(Vector2(p.x, p.z) if p is Vector3 else Vector2(p)))
		check(race > 14.0, "...well off the race tracks (%.0f m)" % race)
		var others := {"the Gloop Gate": bosses.GATE, "the Goblin Clockyard": bosses.CLOCKYARD, "Boulder Hollow": bosses.HOLLOW,
			"the Secret Garden's wall": Vector2(-74, -75.6), "the Glorp Meadow": root.get_node("Wilds").MEADOW,
			"the Arena Gate": root.get_node("Arena").GATE, "the soccer field": Vector2(78, 90), "the Lily Pond": Vector2(-5, 79)}
		for w in root.get_node("Portals").WORLDS:
			others[str(w.name) + "'s portal"] = w.at
		var near_name := ""
		var near := INF
		for k in others:
			var d: float = at.distance_to(others[k])
			if d < near:
				near = d
				near_name = k
		check(near > 20.0, "...and clear of everything else put in at play time (nearest: %s, %.0f m)" % [near_name, near])
		var outp: Vector3 = quarters.gate_out(id).position
		var cap := CapsuleShape3D.new()
		cap.radius = 0.5
		cap.height = 1.6
		sq.shape = cap
		sq.transform = Transform3D(Basis(), bosses.ground(town, outp.x, outp.z) + Vector3(0, 1.1, 0))
		check(space.intersect_shape(sq, 4).is_empty(), "...and room to come out in front of it")

	# --- Each quarter ---
	var lights := {}
	for id in quarters.ORDER:
		var q: Dictionary = quarters.info(id)
		change_scene_to_file(TOWN)
		await _frames(8)
		await _physics(4)
		if id in quarters.SEAMLESS:
			quarters.enter(id)
		else:
			var c := current_scene.get_node("Crossing %s" % str(q.hour))
			var spot := c.get_node("Crossing Spot")
			check(str(spot.offer.call()).contains(str(q.name)), "the %s Crossing offers the way in" % q.hour)
			spot.act.call()
		await _frames(12)
		await _physics(6)
		var lv := current_scene as Node3D
		check(lv.scene_file_path == quarters.scene_of(id), "...and takes you into %s" % q.name)
		check(quarters.here() == id, "...which knows where you are")
		var p := lv.find_child("Player", true, false) as CharacterBody3D
		await _physics(30)
		check(p.global_position.distance_to(Vector3(0, 1.0, lv.IN_Z - 6.0)) < 2.0 and p.is_on_floor(),
			"...standing on the ground just inside the Crossing")
		var sun := lv.find_child("Sun", false, false) as DirectionalLight3D
		if sun == null:
			sun = lv.find_child("Moon", false, false) as DirectionalLight3D
		lights[id] = [sun.light_energy if sun else 0.0, -rad_to_deg(sun.rotation.x) if sun else 0.0]
		check(lv.get_node_or_null("Dream Sky") != null, "...under its own dream sky")
		check(lv.get_node_or_null("Crossing Home") != null, "...with the Crossing back to the Void behind you")
		var board := lv.get("board_label") as Label3D
		check(board != null and board.text.contains(str(q.faction).to_upper()), "...and the Faction Board says who lives here")
		var placed: Dictionary = lv.get("placed")
		var want: Array = {"midnight": ["moonwatch tower", "waystone", "star crystal", "moon lamp", "telescope"],
			"dawn": ["sunrise hall", "flower head", "rose arch", "standing stone", "hay bale"],
			"noon": ["stand", "spotlight tower", "start arch", "palm"],
			"dusk": ["story beacon", "lantern hut", "lantern post", "lantern tree", "bench"]}[id]
		var missing := []
		for k in want:
			if int(placed.get(k, 0)) == 0:
				missing.append(k)
		check(missing.is_empty(), "...its places are built (%s)%s" % [", ".join(want), "" if missing.is_empty() else " missing " + str(missing)])
		check(int(placed.get("flag", 0)) >= 8, "...flying the faction's flags")
		# Nothing new unbaked: every model is from models/props, and the plain surfaces wear patches
		var plain := 0
		for mi in lv.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
			if m and m.resource_name in ["Quarter Path", "Quarter Stage", "Quarter Hall Floor"] and not m.has_meta("detail_surface"):
				plain += 1
		check(plain == 0, "...and the paths and floors wear baked patches (%d plain)" % plain)
		# Really walk in from the Crossing to the board
		var goal: Vector3 = lv.BOARD_AT + Vector3(2.0, 0, 2.0)
		var walked := false
		for i in 900:
			var to := goal - p.global_position
			to.y = 0
			if to.length() < 2.5:
				walked = true
				break
			_steer(p, to.normalized())
			await physics_frame
		_release()
		check(walked, "...you can walk in from the Crossing to the Faction Board")
		# The way back
		var home := lv.get_node("Crossing Home")
		var hs := home.get_node("Crossing Spot")
		check(str(hs.offer.call()) == "cross back to the Void", "...and the way back offers the Void")
		hs.act.call()
		await _frames(12)
		await _physics(10)
		check(current_scene.scene_file_path == TOWN, "...which takes you back to the Void")
		if id in quarters.SEAMLESS:
			continue
		var tp := current_scene.find_child("Player", true, false) as Node3D
		var out: Vector3 = quarters.gate_out(id).position
		check(Vector2(tp.global_position.x, tp.global_position.z).distance_to(Vector2(out.x, out.z)) < 2.0,
			"...in front of the %s Crossing" % q.hour)
	if lights.size() == 4:
		check(lights.midnight[0] < lights.dawn[0] and lights.midnight[0] < lights.noon[0], "Midnight is dark (moonlight only)")
		check(lights.noon[1] > 60.0 and lights.noon[0] > lights.dusk[0], "Noon's sun is high and bright")
		check(lights.dawn[1] < 20.0 and lights.dusk[1] < 20.0, "Dawn's and Dusk's suns are low")

	for id in quarters.SEAMLESS:
		await _seamless(id)

	# --- Time spent, warmth, saving ---
	quarters.reset()
	quarters.counting = true
	quarters.enter("dusk")
	await _frames(12)
	await _physics(6)
	var before: float = quarters.seconds.get("dusk", 0.0)
	await create_timer(1.0).timeout
	check(float(quarters.seconds.get("dusk", 0.0)) > before + 0.5, "time in a quarter is counted (%.1f s)" % float(quarters.seconds.get("dusk", 0.0)))
	quarters.counting = false
	quarters.seconds = {"dusk": 0.0}
	check(quarters.warmth("dusk") == 0 and quarters.hello("dusk").contains("Who's this"), "a new face at first")
	quarters.seconds = {"dusk": 3.0 * 60.0}
	check(quarters.warmth("dusk") == 1 and quarters.hello("dusk").contains("wave"), "a few minutes and they wave hello")
	quarters.seconds = {"dusk": 12.0 * 60.0, "noon": 40.0 * 60.0}
	check(quarters.warmth("dusk") == 2 and quarters.warmth("noon") == 3, "longer and they're good friends, then best friends")
	check(quarters.favourite() == "noon", "...and the favourite quarter is the one you spent longest in")
	check(quarters.warmth("midnight") == 0, "...while a quarter you've not visited still knows you as a new face (nothing locked)")
	var lv2 := current_scene
	lv2.call("_refresh_board")
	var bt: String = (lv2.get("board_label") as Label3D).text
	check(bt.find("Highsun") < bt.find("Lanternlight") and bt.contains("best friends"), "the board ranks who knows you best")
	var saved: Dictionary = quarters.save_data()
	quarters.reset()
	quarters.load_data(saved)
	check(is_equal_approx(float(quarters.seconds.get("noon", 0.0)), 2400.0), "time spent is saved and loaded")
	game.hold_saves = false
	game.save_game()
	game.hold_saves = true
	var sj = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	check(sj is Dictionary and sj.get("quarters", {}).get("seconds", {}).has("noon"), "...in the game's save")
	quarters.reset()
	game.load_game()
	check(is_equal_approx(float(quarters.seconds.get("noon", 0.0)), 2400.0), "...and loaded back with it")
	game._reset_state()
	check(quarters.seconds.is_empty(), "a new game starts every faction fresh")
	for t in [quarters.hello("dusk"), bt]:
		check(not str(t).to_lower().contains("chaos"), "no spoilers in what the quarters say")

	# --- PlayMap ---
	var pm := root.get_node("PlayMap")
	check(pm.recording == false, "PlayMap doesn't record during tools and tests")
	pm.recording = true
	pm.data = {}
	var pl := current_scene.find_child("Player", true, false) as Node3D
	check(pm.sample(), "a sample counts where you are")
	var key: String = current_scene.scene_file_path
	var cell := "%d,%d" % [floori(pl.global_position.x / pm.CELL), floori(pl.global_position.z / pm.CELL)]
	check(int(pm.data.get(key, {}).get("cells", {}).get(cell, 0)) == 1 and pm.seconds_in(key) == pm.SAMPLE,
		"...the square you're standing on, in the place you're in")
	pm.write()
	var on_disk = JSON.parse_string(FileAccess.get_file_as_string(PLAY_MAP))
	check(on_disk is Dictionary and on_disk.places.has(key), "...written to its own file on this computer")
	var keep: Dictionary = pm.data.duplicate(true)
	pm.data = {}
	pm.load_for_slot()
	check(int(pm.data.get(key, {}).get("cells", {}).get(cell, 0)) == int(keep[key].cells[cell]) and pm.seconds_in(key) == pm.SAMPLE,
		"...and read back")
	pm.clear()
	check(pm.data.is_empty() and not JSON.parse_string(FileAccess.get_file_as_string(PLAY_MAP)).places.has(key), "a new game clears it")
	pm.recording = false
	_finish()


# Each quarter is part of the town: walked to through its own pass, streamed in as you come near, freed as you go,
# with the sky turning to the quarter's hour on the way.
const PASS_ROUTE := [Vector2(2, 6), Vector2(2.5, 24), Vector2(1, 44), Vector2(0, 74)]   # (sideways, out) in the gorge


func _seamless(id: String) -> void:
	var S := load("res://scripts/quarter_stream.gd")
	var clock := root.get_node("Clock")
	var name: String = id.capitalize()
	var was := current_scene
	change_scene_to_file(TOWN)
	# Wait for the new town to really be in (the last one's freeing can take a few frames), so nothing below holds
	# on to the old one
	for i in 300:
		await process_frame
		if current_scene != null and current_scene != was and current_scene.is_inside_tree():
			break
	await _frames(8)
	await _physics(4)
	var town := current_scene as Node3D
	var st := town.get_node_or_null(S.node_name(id))
	check(st != null, "%s: the pass's streamer is in the town" % name)
	if st == null:
		return
	var mouth: Vector2 = S.mouth_of(id)
	var out: Vector2 = S.out_of(id)
	var at := func(side: float, d: float) -> Vector3:
		# A spot in the pass: d metres out through the mouth, side metres across (the level's own x)
		var b := Basis(Vector3.UP, atan2(-out.x, -out.y))
		var o: Vector3 = S.origin_3d(id)
		return o + b * Vector3(side, 0, S.OUT - d)
	var p := town.find_child("Player", true, false) as CharacterBody3D
	var far := mouth - out * 240.0            # well back in town, past FREE_AT from this pass
	# ...but never in a doorway (Dawn's spot was the Potion Shop's door, which took her inside)
	var doors: Array = []
	for n in town.find_children("*", "Area3D", true, false):
		if n.get_script() == load("res://scripts/door.gd"):
			doors.append(n)
	var side := Vector2(-out.y, out.x)
	for k in [0.0, 14.0, -14.0, 28.0, -28.0, 42.0, -42.0]:
		var spot: Vector2 = mouth - out * 240.0 + side * k
		var clear := true
		for d in doors:
			if Vector2(d.global_position.x, d.global_position.z).distance_to(spot) < 9.0:
				clear = false
		if clear:
			far = spot
			break
	p.global_position = Vector3(far.x, 2, far.y)
	await _frames(30)
	await _physics(10)
	check(st.get("level") == null, "...nothing of it is there while you're far off")
	check(town.get_node_or_null("Pass Walls %s/Pass Gate" % name) != null and not st.get("gate").disabled,
		"...the gap in the town's wall is held shut until it's built")
	check(float(clock.sky_pull.get("k", 0.0)) < 0.01, "...and the town's sky is its own")
	check(quarters.here() == quarters.TURNING, "...where you're in the Turning Quarter")
	# Come near: it's read and built ahead of you
	var near := mouth - out * 86.0
	p.global_position = Vector3(near.x, 2, near.y)
	var built := false
	for i in 900:
		await process_frame
		if st.is_built():
			built = true
			break
	check(built, "coming near the pass, the %s Quarter is built ahead of you" % name)
	await _physics(4)
	check(st.get("gate").disabled, "...and the gap opens")
	var lv := st.get("level") as Node3D
	var placed: Dictionary = lv.get("placed") if lv else {}
	var want := ["pass wall", "pass spur", "pass lamp", "pass bits"]
	if id == "midnight":
		want += ["outcrop", "fireflies", "moonwatch tower", "waystone"]
	var missing := []
	for k in want:
		if int(placed.get(k, 0)) == 0:
			missing.append(k)
	check(missing.is_empty(), "...with its winding pass and places%s" % ("" if missing.is_empty() else " (missing %s)" % str(missing)))
	check(lv != null and lv.get_node_or_null("Crossing Home") == null, "...and no door: it's the same world")
	# Really walk through the pass
	var start: Vector3 = at.call(2.0, -18.0)
	p.global_position = start + Vector3(0, 1.5, 0)
	p.velocity = Vector3.ZERO
	await _physics(20)
	var sky_town: float = float(clock.sky_pull.get("k", 0.0))
	var reached := 0
	for r in PASS_ROUTE:
		var goal: Vector3 = at.call(r.x, r.y)
		for i in 700:
			var to: Vector3 = goal - p.global_position
			to.y = 0
			if to.length() < 2.0:
				reached += 1
				break
			_steer(p, to.normalized())
			await physics_frame
		_release()
		if reached == 0:
			break
	check(reached == PASS_ROUTE.size(), "you can really walk from the town through the pass into the %s Quarter (%d of %d)" % [name, reached, PASS_ROUTE.size()])
	await _frames(20)
	check(quarters.here() == id, "...which knows you're in the %s Quarter (says %s)" % [name, quarters.here()])
	var k_in: float = float(clock.sky_pull.get("k", 0.0))
	var to_hour: float = float(clock.sky_pull.get("to", -1.0))
	check(sky_town < 0.2 and k_in > 0.99 and is_equal_approx(to_hour, float(quarters.SKY_HOUR[id])),
		"...and the sky has turned to its hour on the way (%.2f -> %.2f, hour %.1f)" % [sky_town, k_in, to_hour])
	# Walking along the outside of the town's wall beside the pass doesn't turn the sky
	var beside := mouth + out * -2.0 + Vector2(-out.y, out.x) * 80.0
	check(quarters.sky_k(Vector3(beside.x, 0, beside.y), id) < 0.05, "...but standing well to the side of the pass doesn't")
	# Its ground doesn't poke into another quarter that's built at the same time
	for other in quarters.SEAMLESS:
		if other != id:
			var gap: float = S.origin_of(id).distance_to(S.origin_of(other))
			check(gap > 2.0 * load("res://scripts/quarter_level.gd").WALL_R, "...its ring stays clear of the %s Quarter's (%.0f m apart)" % [other, gap])
	# Go far away: it's freed
	p.global_position = Vector3(far.x, 2, far.y)
	await _physics(4)
	for i in 120:
		await process_frame
		if st.get("level") == null:
			break
	await _frames(4)
	check(st.get("level") == null and not st.get("gate").disabled, "going well away frees it, and the gap's held shut again")
	check(town.get_node_or_null("%s Quarter" % name) == null, "...nothing of it left in the town")
	check(float(clock.sky_pull.get("k", 0.0)) < 0.01, "...and the sky is the town's again")
	var far_in: Vector3 = at.call(0.0, 100.0)
	var mouth_in: Vector3 = at.call(0.0, 1.0)
	check(S.in_quarter(far_in, id) and not S.in_quarter(mouth_in, id), "the quarter's ring starts past the pass's mouth")
	clock.sky_pull = {"k": 0.0, "to": 0.0}


func _steer(p: CharacterBody3D, want: Vector3) -> void:
	var b: Basis = p.get_node("SpringArm3D").global_transform.basis
	var fwd := Vector3(-b.z.x, 0, -b.z.z).normalized()
	var rgt := Vector3(b.x.x, 0, b.x.z).normalized()
	var ix := rgt.dot(want)
	var iy := -fwd.dot(want)
	_release()
	if ix > 0:
		Input.action_press("move_right", ix)
	else:
		Input.action_press("move_left", -ix)
	if iy > 0:
		Input.action_press("move_back", iy)
	else:
		Input.action_press("move_forward", -iy)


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
	for pair in [[SAVE, BACKUP], [SETTINGS, SETTINGS_BACKUP], [PLAY_MAP, PLAY_MAP_BACKUP]]:
		if FileAccess.file_exists(pair[1]):
			DirAccess.copy_absolute(pair[1], pair[0])
			DirAccess.remove_absolute(pair[1])
		elif pair[0] != SETTINGS:
			DirAccess.remove_absolute(pair[0])
	print("RESULT %s (%d failed)" % ["PASSED" if failures == 0 else "FAILED", failures])
	quit(1 if failures else 0)
