extends CanvasLayer

# Autoload "Loading": the loading screen between Earth and the Void (plan prompt F5). Game.go() and the title
# screen's Continue call show_for(scene) just before they change scene; it only shows when the trip is from one world
# to another (Earth, the Void, the Scary World, the title screen), never for a door into a shop or back out of one. A deep purple screen, a tip,
# and a little alien bobbing and waving (drawn in code), up for at least MIN_TIME so it can be read, and gone again
# once the new place is ready. Tests: tools/test_title.gd.
#
# Since 25 Nov 2026 (Hayden: "loading screens have gotten pretty horrendous. sometimes when you exit buildings, there's
# no loading screen at all and its just a still frame of an older version of the game") every trip goes through
# travel(). The old way changed scene in one go: the screen froze on the last picture while the new place loaded, then
# showed it plain for a moment while WorldDetail dressed it (mountains, baked props, merging: the "older version").
# travel() puts a cover up first and lets it reach the screen, loads the new place on a loader thread
# (ResourceLoader.load_threaded_request, as Godot's own docs and most open-source Godot loading screens do), swaps to
# it, and only takes the cover away once WorldDetail has dressed it. Trips between worlds get the tip and the alien;
# a door into a room or back out gets a quick fade through dark. Headless runs (tests) change scene the old quick way
# unless force_threaded is on.

const MIN_TIME := 1.4
const DOOR_FADE := 0.15                      # a door's fade to dark, and (x2) back
const DRESS_WAIT := 8.0                      # never wait longer than this for the new place to be dressed
const WORLDS := ["res://scenes/earth/earth.tscn", "res://scenes/town/town.tscn",
	"res://scenes/scary_world/scary_world.tscn", "res://scenes/title/title.tscn"]
# Short, true tips (Hayden's 14 Nov 2026 rule: a few words, the button's name filled in by Settings.fill). Each can
# wait for a flag, so a tip never talks about something the player hasn't met yet. The overnight polish (15 Nov 2026)
# took out the ones the game had moved past: "An Earth hour is a whole Void day" (the Void's day loops now), "new
# requests every night", and the unclear "Any race place counts".
const TIPS := [
	["Stuck? Touch the old oak!", "oak_woken"],
	["{player_menu} opens your map and quests.", ""],
	["Stars on the map show the way.", ""],
	["Hold {aim}, then {shoot}!", "bb_thanked"],
	["{gadget_wheel} picks a gadget.", "bb_thanked"],
	["Found a watch? Show Dash!", "bb_thanked"],
	["On a board: hold {jump}, let go!", ""],
	["Pop Gloops for sparkles!", ""],
	["Tally's board has jobs!", "fn_met_tally"],
	["{friend} does your friend's move!", "party"],
	["Wave at the little aliens!", "fn_met_tally"],
	["Saturday evening: a fair!", ""],
	["Hallow's Eve: knock knock!", ""],
	["A big party every season!", ""],
	["Check the Calendar!", ""],
	["Weekends: friends play outside!", ""],
	["Bump into things. Boink!", ""],
]

# Before the old oak has opened for them (a new game's first day), only tips that don't give the Void away
# (Hayden's day 1 playtest, 11 Nov 2026: no spoilers before things happen)
const FIRST_DAY_TIPS := [
	"{player_menu} opens your map and quests.",
	"Stars on the map show the way.",
	"Saturday evening: a fair!",
	"Hallow's Eve: knock knock!",
	"Check the Calendar!",
	"Weekends: friends play outside!",
]
const STARS := 60                            # little twinkling stars behind the alien

var tip := ""
var showing := false
var busy := false                            # a trip's under way: Game.go() ignores another until it's done
var force_threaded := false                  # tests: travel() the real way even headless
# How long each part of the last trip took, in ms (tools/profile_loading.gd reads it): "cover" (the cover reaching
# the screen), "load" (reading the scene off disk on the loader thread), "enter" (making the scene and its _ready()s,
# on the main thread), "dress" (waiting for WorldDetail), "hold" (MIN_TIME's wait) and "total".
var last_timings := {}
var _fade: ColorRect                         # the quick cover for doors
var _panel: Control
var _tip_label: Label
var _where_label: Label
var _alien: Control
var _sky: Control
var _stars: Array = []                       # [position 0..1, size, twinkle speed, phase]
var _shown_at := 0
var _rng := RandomNumberGenerator.new()

# Reading ahead (30 Nov 2026, Hayden: "i do want to optimize the loading"). Measured with tools/profile_loading.gd,
# most of a trip was reading things off disk: the Void's own scene (~7 s in the cloud) and every baked model its
# dressing uses (~6 s), all read again on every visit, even straight back from a portal world or a shop. So:
# - Earth's and the Void's scenes are kept once read (HUBS, _packed): going back to either reads nothing.
# - The baked models are kept by detail_props.gd (_scene(), keep_only()) for the hubs and the last few places.
# - While you play, the hub you're not in, and the baked models it used last time (remembered in HINTS between
#   games), are read ahead in the background, one thing at a time on one loader thread with no sub-threads (the
#   28 Nov crash, see travel()), and never while a trip's on. So the first trip of a game is quick too.
# The open-source loaders we compared (Maaack/Godot-Scene-Loader, jocamar/Godot-Common-Game-Framework's scene
# cache, ImmersiveRPG/GodotAsyncLoader, DigitallyTailored/Godot-Open-World-Database's chunks) all read on a thread
# and keep what's likely to be needed again; the quarters coming round the Void will stream the same way.
const HUBS := ["res://scenes/earth/earth.tscn", "res://scenes/town/town.tscn"]
const HINTS := "user://load_hints.json"
const KEEP_RECENT := 2                       # places besides the hubs whose baked models stay read
const READ_AHEAD_AFTER := 8.0                # seconds after a place is fully dressed before reading ahead starts
# Measured on Hayden's PC (RTX 4070 SUPER, 12 GB): keeping everything held 7 to 9 GB of video memory, and with the
# card that full, merging a place's still pieces (static_batch.gd reads every mesh back off the card) went from about
# 2 s to as much as 2 minutes. So past VIDEO_BUDGET only the hubs are kept and nothing more is read ahead.
const VIDEO_BUDGET := 4.5 * 1024 * 1024 * 1024
const DETAIL := preload("res://scripts/detail_props.gd")
var read_ahead := true                       # tests can switch it off
var keep := true                             # false: keep nothing between trips (the old way; profile_loading.gd --no-keep)
var _packed := {}                            # hub scene path -> PackedScene
var _queue: Array = []                       # paths still to read ahead
var _reading := ""                           # the one path being read ahead now
var _hints := {}                             # place -> the baked models it used (saved in HINTS)
var _recent: Array = []                      # the last places visited, newest last
var _here_since := 0
var _here_path := ""                         # the place _here_since is for: reading ahead waits till it's settled
var _soon := 0                               # how many paths at the front were asked for by read_soon()


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_build()
	get_tree().scene_changed.connect(_on_scene_changed)
	_load_hints()


func is_world_trip(scene_path: String) -> bool:
	# From one world to another (not a door into a shop or a room, or back out of one)
	var here := get_tree().current_scene
	var from := here.scene_file_path if here else ""
	var worlds := WORLDS.duplicate()
	for w in Portals.WORLDS:                     # the portal worlds count as worlds too (scripts/portals.gd)
		if str(w.scene) != "":
			worlds.append(str(w.scene))
	worlds.append(Bosses.KINGDOM)                # ...and the Gloop King's kingdom (scripts/gloop_kingdom.gd)
	worlds.append_array(Bosses.lair_scenes())     # ...and the other bosses' lairs (scripts/boss_lair.gd)
	worlds.append(Arena.LEVEL)                   # ...and the Star Arena (scripts/arena_level.gd)
	worlds.append(Farm.SECRET_GARDEN)            # ...and the real Secret Garden (scripts/secret_garden.gd)
	for id in Races.TRACKS:                      # ...and the race circuits (scripts/races.gd)
		if Races.TRACKS[id].has("circuit"):
			worlds.append(str(Races.TRACKS[id].scene))
	return not (scene_path == from or not scene_path in worlds or not (from in worlds or from == ""))


func show_for(scene_path: String) -> void:
	if not is_world_trip(scene_path):
		return                                   # a door into a shop or a room, or back out of one: no loading screen
	_show_panel(scene_path)


func _show_panel(scene_path: String) -> void:
	var tips := tips_now()
	tip = Settings.fill(tips[_rng.randi() % tips.size()])
	_tip_label.text = tip
	_where_label.text = {"res://scenes/earth/earth.tscn": "Off to Earth...", "res://scenes/town/town.tscn": "Off to the Void...",
		"res://scenes/scary_world/scary_world.tscn": "Off to Dusk's Embrace..."}.get(scene_path,
		("Through the portal to %s..." % Portals.world_for_scene(scene_path).name) if Portals.is_world_scene(scene_path) \
		else ("Off to the race..." if Races.is_circuit(scene_path) else ("Into the Gloop Kingdom..." if scene_path == Bosses.KINGDOM \
		else (("Into %s..." % Bosses.LAIRS[Bosses.lair_for_scene(scene_path)].name) if Bosses.lair_for_scene(scene_path) != "" \
		else ("Into the Star Arena..." if scene_path == Arena.LEVEL \
		else ("Into the Secret Garden..." if scene_path == Farm.SECRET_GARDEN else "Loading..."))))))
	_panel.visible = true
	_panel.modulate.a = 1.0
	showing = true
	_shown_at = Time.get_ticks_msec()


func tips_now() -> Array:
	# The tips that fit this save: none that give the Void away before the oak's opened, and none about someone or
	# something the player hasn't met yet
	if not HummingOak.awake():
		return FIRST_DAY_TIPS
	var out := []
	for t in TIPS:
		var need := str(t[1])
		if need == "" or (need == "party" and not Party.joined.is_empty()) or Dialogue.flags.has(need):
			out.append(str(t[0]))
	return out


func travel(scene_path: String) -> void:
	# Go to another scene with a cover up the whole way (see the top). Game.go() and friends call this.
	if busy:
		return
	if DisplayServer.get_name() == "headless" and not force_threaded:
		show_for(scene_path)
		get_tree().call_deferred("change_scene_to_file", scene_path)
		return
	busy = true
	var world_trip := is_world_trip(scene_path)
	var tree := get_tree()
	last_timings = {"scene": scene_path}
	var t0 := Time.get_ticks_usec()
	var t := t0
	if world_trip:
		_show_panel(scene_path)
	else:
		showing = true
		_shown_at = Time.get_ticks_msec()
		_fade.visible = true
		_fade.color.a = 0.0
		var tw := create_tween()
		tw.tween_property(_fade, "color:a", 1.0, DOOR_FADE)
		await tw.finished
	# Let the cover reach the screen before anything heavy happens, and stop the old place meanwhile
	await tree.process_frame
	await tree.process_frame
	var old := tree.current_scene
	if old:
		old.process_mode = Node.PROCESS_MODE_DISABLED
	t = _lap("cover", t)
	var packed := await _read(scene_path)
	t = _lap("load", t)
	if packed == null or tree.change_scene_to_packed(packed) != OK:
		if is_instance_valid(old):
			old.process_mode = Node.PROCESS_MODE_INHERIT
		_uncover(world_trip)
		return
	await tree.scene_changed
	t = _lap("enter", t)
	# Wait for the new place to be dressed (and, between worlds, its first later merge), then two frames drawn
	var waited := 0.0
	while waited < DRESS_WAIT:
		var s := tree.current_scene
		var ready_for: Node = WorldDetail.settled_for if world_trip else WorldDetail.dressed_for
		if s == null or ready_for == s or not WorldDetail.enabled:
			break
		await tree.process_frame
		waited += get_process_delta_time()
	await tree.process_frame
	await tree.process_frame
	t = _lap("dress", t)
	if world_trip:
		var left := MIN_TIME - (Time.get_ticks_msec() - _shown_at) / 1000.0
		if left > 0.0:
			await tree.create_timer(left, true, false, true).timeout
	t = _lap("hold", t)
	last_timings["total"] = (t - t0) / 1000.0
	_arrived(scene_path, packed)
	_uncover(world_trip)


func _read(scene_path: String) -> PackedScene:
	# The scene, from what's kept if we have it, else read on the loader thread while the cover animates.
	# One loader thread, no sub-threads (the last argument). With sub-threads on, Godot hands every model, texture and
	# sub-scene to its own worker, and those workers share locks; on Hayden's PC two loads into the Void (28 Nov 2026,
	# with the bigger AI-made Nina) crashed on a worker locking a lock another had already freed (both crash dumps:
	# WorkerThread, ntdll RtlEnterCriticalSection, deep in nested sub-resource loads). One thread is a little slower
	# but never races itself, and the cover keeps animating either way. So a read ahead that's under way finishes
	# first (it's the same path, or one model: short), and only then is the scene asked for.
	var tree := get_tree()
	while _reading != "":
		_pump()
		if _reading != "":
			await tree.process_frame
	if _packed.has(scene_path):
		return _packed[scene_path]
	var packed: PackedScene
	if ResourceLoader.load_threaded_request(scene_path, "PackedScene", false) == OK:
		while true:
			var st := ResourceLoader.load_threaded_get_status(scene_path)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				packed = ResourceLoader.load_threaded_get(scene_path) as PackedScene
				break
			if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				break
			await tree.process_frame
	if packed == null:
		packed = load(scene_path) as PackedScene
	return packed


func _arrived(scene_path: String, packed: PackedScene) -> void:
	# Keep what's worth keeping, remember what this place read, and line up the next things to read ahead
	if scene_path in HUBS and packed and keep:
		_packed[scene_path] = packed
	_recent.erase(scene_path)
	_recent.append(scene_path)
	while _recent.size() > KEEP_RECENT + 1:
		_recent.pop_front()
	_note_models(scene_path)
	var models: Array = DETAIL.models_for(scene_path)
	if not models.is_empty() and models != _hints.get(scene_path, []):
		_hints[scene_path] = models
		_save_hints()
	var places: Array = HUBS.duplicate()
	for p in _recent:
		if not p in places:
			places.append(p)
	if not keep:
		_packed.clear()
		places = []
	elif over_budget():
		places = HUBS.duplicate()
	DETAIL.keep_only(places)
	_queue.clear()
	if read_ahead and keep and not over_budget():
		for hub in HUBS:
			if hub == scene_path:
				continue
			if not _packed.has(hub):
				_queue.append(hub)
			for m in _hints.get(hub, []):
				_queue.append(str(m))
		for m in _hints.get(scene_path, []):
			_queue.append(str(m))              # (anything this place reads later on, already noted, is ready)
	_here_since = -1                         # set once WorldDetail has finished with the place (_pump)
	_here_path = scene_path


func over_budget() -> bool:
	return Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) > VIDEO_BUDGET


func _settled() -> bool:
	# Reading ahead uploads to the card while WorldDetail is still merging and dressing (which reads meshes back off
	# it): wait till the place is settled (or the detail pipeline is off)
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != _here_path:
		return false
	return not WorldDetail.enabled or WorldDetail.settled_for == scene


func _note_models(scene_path: String) -> void:
	# Every model the place was made from (characters, creatures, rides...: any node that's an instanced .glb or
	# .tscn), so it's kept and read ahead like the baked ones. They're all read already, so load() is instant here.
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != scene_path:
		return
	var seen := {}
	for n in scene.find_children("*", "", true, false):
		var p := n.scene_file_path
		if p != "" and not seen.has(p) and (p.ends_with(".glb") or p.ends_with(".tscn")):
			seen[p] = true
	for p in seen:
		DETAIL.note_used(scene_path, p, load(p) as PackedScene)


func _pump() -> void:
	# Reads ahead one thing at a time (see the top). Called every frame, and by _read() to finish one off.
	if _reading != "":
		var st := ResourceLoader.load_threaded_get_status(_reading)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var res := ResourceLoader.load_threaded_get(_reading)
			if _reading in HUBS:
				_packed[_reading] = res
			else:
				DETAIL.keep(_reading, res as PackedScene)
		_reading = ""
	if busy or _queue.is_empty() or not read_ahead:
		return
	if DisplayServer.get_name() == "headless" and not force_threaded:
		return
	if _soon <= 0:
		if _here_since < 0:
			if not _settled():
				return
			_here_since = Time.get_ticks_msec()
		if Time.get_ticks_msec() - _here_since < READ_AHEAD_AFTER * 1000:
			return
		if over_budget():
			_queue.clear()
			return
	while not _queue.is_empty():
		var p := str(_queue.pop_front())
		_soon = maxi(_soon - 1, 0)
		if _packed.has(p) or DETAIL.is_kept(p) or not ResourceLoader.exists(p):
			continue
		if ResourceLoader.load_threaded_request(p, "", false) == OK:
			_reading = p
		break


func _arrive_quick() -> void:
	# As _arrived(), once WorldDetail has dressed the place (so what it read is known)
	var tree := get_tree()
	var scene := tree.current_scene
	var waited := 0
	while is_instance_valid(scene) and scene == tree.current_scene and WorldDetail.enabled \
			and WorldDetail.dressed_for != scene and waited < 600:
		await tree.process_frame
		waited += 1
	if is_instance_valid(scene) and scene == tree.current_scene and not busy:
		_arrived(scene.scene_file_path, null)


func read_soon(paths: Array) -> void:
	# Something you're walking up to (a quarter beyond the Void's edge: scripts/quarter_stream.gd) wants these read
	# now: they go to the front of the queue and don't wait for the place to settle. Still one at a time, on a thread.
	var fresh: Array = []
	for p in paths:
		if not DETAIL.is_kept(str(p)) and str(p) != _reading and not fresh.has(str(p)):
			fresh.append(str(p))
	for p in fresh:
		_queue.erase(p)
	_queue = fresh + _queue
	_soon = fresh.size()


func reading_ahead() -> bool:
	return _reading != "" or not _queue.is_empty()


func forget_kept() -> void:
	# Tests: start with nothing kept
	_packed.clear()
	_queue.clear()
	DETAIL.keep_only([])


func _load_hints() -> void:
	if not FileAccess.file_exists(HINTS):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(HINTS))
	if data is Dictionary:
		_hints = data


func _save_hints() -> void:
	var f := FileAccess.open(HINTS, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_hints))


func _lap(part: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	last_timings[part] = (now - since) / 1000.0
	return now


func _uncover(world_trip: bool) -> void:
	var tw := create_tween()
	if world_trip:
		tw.tween_property(_panel, "modulate:a", 0.0, 0.35)
	else:
		tw.tween_property(_fade, "color:a", 0.0, DOOR_FADE * 2.0)
	await tw.finished
	_panel.visible = false
	_fade.visible = false
	showing = false
	busy = false


func _on_scene_changed() -> void:
	if not busy:
		_arrive_quick.call_deferred()            # a change that didn't go through travel() (tests, headless)
	if not showing or busy:
		return
	var left := MIN_TIME - (Time.get_ticks_msec() - _shown_at) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left, true, false, true).timeout
	var tw := create_tween()
	tw.tween_property(_panel, "modulate:a", 0.0, 0.35)
	await tw.finished
	_panel.visible = false
	showing = false


func _process(_delta: float) -> void:
	_pump()
	if showing:
		_alien.queue_redraw()
		_sky.queue_redraw()


func _build() -> void:
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.06, 0.03, 0.1, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade.visible = false
	add_child(_fade)
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	add_child(_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.06, 0.2)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(bg)
	for i in STARS:
		_stars.append([Vector2(_rng.randf(), _rng.randf()), _rng.randf_range(1.0, 2.6), _rng.randf_range(1.5, 4.0), _rng.randf() * TAU])
	_sky = Control.new()
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.draw.connect(_draw_sky)
	_panel.add_child(_sky)
	_alien = Control.new()
	_alien.set_anchors_preset(Control.PRESET_CENTER)
	_alien.position = Vector2(0, -60)
	_alien.draw.connect(_draw_alien)
	_panel.add_child(_alien)
	_where_label = Label.new()
	_where_label.set_anchors_preset(Control.PRESET_CENTER)
	_where_label.position = Vector2(-300, 70)
	_where_label.size = Vector2(600, 50)
	_where_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_where_label.add_theme_font_size_override("font_size", 34)
	_where_label.add_theme_color_override("font_color", Color(0.93, 0.86, 1.0))
	_panel.add_child(_where_label)
	_tip_label = Label.new()
	_tip_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_tip_label.position = Vector2(-520, -150)
	_tip_label.size = Vector2(1040, 90)
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.add_theme_font_size_override("font_size", 24)
	_tip_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.95))
	_panel.add_child(_tip_label)


func _draw_sky() -> void:
	# Stars twinkling slowly behind everything (still with Reduce motion: they only fade, they don't move)
	var t := Time.get_ticks_msec() / 1000.0
	var size := _sky.size
	for st in _stars:
		var a := 0.35 + 0.45 * (0.5 + 0.5 * sin(t * float(st[2]) + float(st[3])))
		_sky.draw_circle(Vector2(st[0].x * size.x, st[0].y * size.y), float(st[1]), Color(0.9, 0.85, 1.0, a))


func _draw_alien() -> void:
	# A little alien in a shiny hood with huge eyes, bobbing up and down and waving one hand
	var t := Time.get_ticks_msec() / 1000.0
	var bob := sin(t * 3.0) * 8.0
	var c := _alien
	var suit := Color(0.55, 0.85, 1.0)
	var o := Vector2(0, bob)
	c.draw_circle(o + Vector2(0, 52), 30.0, suit.darkened(0.15))              # body
	c.draw_circle(o + Vector2(0, 0), 42.0, suit)                                # hood
	c.draw_circle(o + Vector2(0, 4), 33.0, Color(0.85, 0.95, 0.75))             # face
	for side in [-1.0, 1.0]:
		c.draw_circle(o + Vector2(side * 13.0, 2), 11.0, Color(0.05, 0.03, 0.1))  # big black eyes
		c.draw_circle(o + Vector2(side * 13.0 - 3.0, -2), 3.5, Color(1, 1, 1, 0.9))
	c.draw_circle(o + Vector2(0, 18), 3.0, Color(0.95, 0.6, 0.7))                 # a little nose
	var wave := sin(t * 7.0) * 0.6
	var shoulder := o + Vector2(26, 40)
	var hand := shoulder + Vector2(cos(-1.2 + wave), sin(-1.2 + wave)) * 34.0
	c.draw_line(shoulder, hand, suit.darkened(0.15), 10.0)
	c.draw_circle(hand, 7.0, Color(0.85, 0.95, 0.75))
	c.draw_line(o + Vector2(-26, 40), o + Vector2(-38, 66), suit.darkened(0.15), 10.0)
	c.draw_line(o + Vector2(0, -42), o + Vector2(10, -64), suit, 3.0)            # antenna
	c.draw_circle(o + Vector2(10, -66), 5.0, Color(1.0, 0.85, 0.4))
