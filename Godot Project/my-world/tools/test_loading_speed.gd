extends SceneTree

# Checks what makes trips quick (30 Nov 2026, scripts/loading_screen.gd's "Reading ahead", detail_props.gd _scene(),
# secret_garden_land.gd's kept hill): going back to Earth reads no baked model again and reads Earth's scene from what's
# kept; the baked models Earth used are remembered for reading ahead next game; models nothing kept uses are let go;
# a read ahead finishes in the background and a trip still works while one's lined up; and the Secret Garden's hill is
# the same mesh the second time.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_loading_speed.gd
#
# Your own save is put aside (under its own name) and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.loading_speed_backup.json"
const EARTH := "res://scenes/earth/earth.tscn"
const ARENA := "res://scenes/bosses/arena.tscn"
const SHARD := "res://scenes/portal_worlds/shard_isle.tscn"
const DETAIL := preload("res://scripts/detail_props.gd")
const LAND := preload("res://scripts/secret_garden_land.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(600.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_put_save_back()
		quit(1))
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	var game := root.get_node("Game")
	game.hold_saves = true
	game.needs_creator = false
	root.get_node("Settings").tips = false
	var loading := root.get_node("Loading")
	loading.force_threaded = true
	loading.forget_kept()

	await _trip(loading, EARTH)
	check(loading.last_timings.get("scene", "") == EARTH, "a trip to Earth goes the real way (%s)" % loading.last_timings)
	var earth_models: Array = DETAIL.models_for(EARTH)
	check(earth_models.size() > 10, "Earth's dressing used its baked models (%d)" % earth_models.size())
	check(earth_models.all(func(p: String) -> bool: return DETAIL.is_kept(p)), "...and they're all kept")
	check(loading._packed.has(EARTH), "Earth's scene is kept once read")
	check(loading._hints.get(EARTH, []).size() == earth_models.size(), "...and its models are remembered for next game")
	var on_disk = JSON.parse_string(FileAccess.get_file_as_string(loading.HINTS))
	check(on_disk is Dictionary and (on_disk as Dictionary).has(EARTH), "...in %s" % loading.HINTS)

	await _trip(loading, ARENA)
	var arena_only := DETAIL.models_for(ARENA).filter(func(p: String) -> bool: return not p in earth_models)
	check(not arena_only.is_empty() and DETAIL.is_kept(arena_only[0]), "the Star Arena's own models are kept too (%d)" % arena_only.size())
	# Three more places push the arena out of the last KEEP_RECENT (and the one you're in)
	await _trip(loading, SHARD)
	await _trip(loading, "res://scenes/portal_worlds/tide_reef.tscn")
	await _trip(loading, "res://scenes/portal_worlds/rootmind.tscn")
	var others := DETAIL.models_for(SHARD) + DETAIL.models_for("res://scenes/portal_worlds/tide_reef.tscn") \
		+ DETAIL.models_for("res://scenes/portal_worlds/rootmind.tscn")
	check(not arena_only.any(func(p: String) -> bool: return DETAIL.is_kept(p) and not p in others),
		"...and let go once it's not one of the last %d places" % loading.KEEP_RECENT)

	DETAIL.load_usec = 0
	await _trip(loading, EARTH)
	check(loading.last_timings.get("load", 99.0) < 50.0, "back to Earth: its scene comes from what's kept (%.0f ms)" % loading.last_timings.get("load", -1.0))
	check(DETAIL.load_usec == 0, "...and no baked model is read again (%.0f ms)" % (DETAIL.load_usec / 1000.0))

	# Reading ahead: the Void and its models get read in the background while you're on Earth
	loading._here_since = -100000
	var t0 := Time.get_ticks_msec()
	while loading.reading_ahead() and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	check(loading._packed.has("res://scenes/town/town.tscn"), "while you're on Earth, the Void's scene is read ahead")
	check(not loading.reading_ahead(), "...one thing after another, till there's nothing left")

	# A trip while a read ahead is lined up still works (it waits for the one under way)
	loading._queue = ["res://models/props/surfaces/stone.glb"]
	loading._here_since = -100000
	await process_frame
	await _trip(loading, ARENA)
	check(current_scene and current_scene.scene_file_path == ARENA and not loading.busy, "a trip with a read ahead under way still gets there")

	# The Secret Garden's hill is made once
	var a := LAND.new()
	a.build()
	var b := LAND.new()
	b.build()
	var ma := (a.get_node("Garden Hill") as MeshInstance3D).mesh
	var mb := (b.get_node("Garden Hill") as MeshInstance3D).mesh
	check(ma == mb, "the Secret Garden's hill is the same mesh the second time")
	check(FileAccess.file_exists(LAND.CACHE), "...and it's kept for next game (%s)" % LAND.CACHE)
	var shape := (b.get_node("Garden Ground/Ground Shape") as CollisionShape3D).shape as HeightMapShape3D
	check(shape.map_data.size() == shape.map_width * shape.map_depth and is_equal_approx(shape.map_data[shape.map_width * 240 + 176],
		LAND.height(0.0, 200.0)), "...with its ground the right height (%.2f m up the hill)" % LAND.height(0.0, 200.0))
	a.free()
	b.free()

	loading.force_threaded = false
	_put_save_back()
	print("RESULT %s" % ("OK (0 failed)" if failures == 0 else "FAILED (%d failed)" % failures))
	quit(0 if failures == 0 else 1)


func _trip(loading: Node, path: String) -> void:
	loading.travel(path)
	var t0 := Time.get_ticks_msec()
	await process_frame
	while loading.busy and Time.get_ticks_msec() - t0 < 120000:
		await process_frame


func _put_save_back() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	elif FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
