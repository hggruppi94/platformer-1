extends SceneTree

# How long every trip between places takes, and where the time goes (a diagnosis tool, 30 Nov 2026: Hayden wants
# loading faster before the map grows). It goes to each place the way the game does (Loading.travel(), the real
# threaded way, with the cover up), with your own progress read from your save (put aside and back as the tests do,
# and never written), and prints for each trip:
#   cover / load / enter / dress / hold / total   (Loading.last_timings: see loading_screen.gd)
#   the dressing's own steps                       (WorldDetail.last_dress_ms: see world_detail.gd)
#   the worst frame in the 4 s after the cover's gone (a hitch the player sees)
# Run it with a window (the cloud: xvfb-run ... --rendering-driver opengl3):
#   godot --path "Godot Project/my-world" --script res://tools/profile_loading.gd [-- <only paths with this>] [--twice]
# [--no-keep] [--no-read-ahead]
# --twice goes to every place a second time, to see what's left once things are cached.

const SAVE := "user://save.json"
const BACKUP := "user://save.profile_loading_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.profile_loading_backup.cfg"
const PLACES := ["res://scenes/earth/earth.tscn", "res://scenes/town/town.tscn", "res://scenes/school/school.tscn",
	"res://scenes/secret_garden/secret_garden.tscn", "res://scenes/scary_world/scary_world.tscn",
	"res://scenes/bosses/gloop_kingdom.tscn", "res://scenes/bosses/arena.tscn"]
const AFTER := 4.0
const DETAIL := preload("res://scripts/detail_props.gd")

var rows := []


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	create_timer(3000.0, true, false, true).timeout.connect(func() -> void:
		print("TIMED OUT")
		_finish())
	_run.call_deferred()


func _places() -> Array:
	var out := PLACES.duplicate()
	for f in DirAccess.get_files_at("res://scenes/portal_worlds"):
		if f.ends_with(".tscn"):
			out.append("res://scenes/portal_worlds/" + f)
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if not only.is_empty():
		out = out.filter(func(p: String) -> bool: return only[0] in p)
	return out


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	game.hold_saves = true
	game.load_game()
	game.hold_saves = true
	game.needs_creator = false
	game.pending_message = ""
	root.get_node("Settings").tips = false
	root.get_node("Clock").set("pulls_home", false)
	var loading := root.get_node("Loading")
	var wd := root.get_node("WorldDetail")
	loading.force_threaded = true
	loading.keep = not "--no-keep" in OS.get_cmdline_user_args()
	loading.read_ahead = not "--no-read-ahead" in OS.get_cmdline_user_args()
	print("GPU: ", RenderingServer.get_video_adapter_name(), "  lighting: ", root.get_node("Settings").get("lighting"))
	var passes := 2 if "--twice" in OS.get_cmdline_user_args() else 1
	for p in passes:
		for path in _places():
			DETAIL.load_usec = 0
			loading.travel(path)
			var t0 := Time.get_ticks_msec()
			await process_frame
			while loading.busy and Time.get_ticks_msec() - t0 < 120000:
				await process_frame
			# The worst frame the player sees once the cover's gone
			var worst := 0.0
			var last := Time.get_ticks_usec()
			var t_end := Time.get_ticks_msec() + int(AFTER * 1000)
			while Time.get_ticks_msec() < t_end:
				await process_frame
				var now := Time.get_ticks_usec()
				worst = maxf(worst, (now - last) / 1000.0)
				last = now
			var t: Dictionary = loading.last_timings
			var d: Dictionary = wd.last_dress_ms
			var row := "%-48s pass %d  total %6.0f  cover %4.0f  load %6.0f  enter %6.0f  dress %6.0f  hold %5.0f  | after: worst frame %5.0f" % [
				path.get_file(), p + 1, t.get("total", -1), t.get("cover", -1), t.get("load", -1), t.get("enter", -1),
				t.get("dress", -1), t.get("hold", -1), worst]
			row += "  mem %4.0f MB  video %4.0f MB" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]
			print(row)
			var steps := []
			for k in d:
				steps.append("%s %.0f" % [k, d[k]])
			print("      dressing: ", ", ".join(steps), "  (reading baked models: %.0f)" % (DETAIL.load_usec / 1000.0))
			rows.append(row)
	print("\n==== SUMMARY (ms) ====")
	for r in rows:
		print(r)
	_finish()


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	elif FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	quit()
