extends SceneTree

# How hard the graphics card works in each place, and what fills its memory (a diagnosis tool, 30 Nov 2026: Hayden
# asked how big games keep the card's work down, and said yes to a video memory check and an FSR render quality
# setting). For each place it goes there the game's way (Loading.travel(), your progress read from your save, put
# aside and back as the tests do, never written), lets it settle, then for every render quality in turn
# (Settings.RENDER_SCALES) prints the graphics card's own time per frame (averaged over a few seconds), the frames a
# second with vsync off, and the video memory in use, split into textures and meshes. With --textures it also lists
# the biggest textures on the card and what format they're in.
# Run it with a window (it can't measure the card headless):
#   godot --path "Godot Project/my-world" --script res://tools/profile_gpu.gd [-- <only paths with this>]
#   [--textures] [--shots <folder>] [--size 2560x1440] [--qualities native,quality,performance] [--secs 4]

const SAVE := "user://save.json"
const BACKUP := "user://save.profile_gpu_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.profile_gpu_backup.cfg"
const PLACES := ["res://scenes/earth/earth.tscn", "res://scenes/town/town.tscn", "res://scenes/school/school.tscn",
	"res://scenes/secret_garden/secret_garden.tscn", "res://scenes/portal_worlds/rhythm_springs.tscn",
	"res://scenes/portal_worlds/far_future.tscn"]
const MB := 1048576.0

var rows := []


func _arg(name: String, fallback: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(name)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else fallback


func _initialize() -> void:
	var size := _arg("--size", "1920x1080").split("x")
	DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	create_timer(3000.0, true, false, true).timeout.connect(func() -> void:
		print("TIMED OUT")
		_finish())
	_run.call_deferred()


func _places() -> Array:
	# A word on its own (not a flag or a flag's value) picks only the places with it in their path
	var args := OS.get_cmdline_user_args()
	var only := ""
	var i := 0
	while i < args.size():
		if args[i] in ["--shots", "--size", "--qualities", "--secs"]:
			i += 2
			continue
		if not args[i].begins_with("--"):
			only = args[i]
		i += 1
	return PLACES.filter(func(p: String) -> bool: return only == "" or only in p)


func _gpu_ms(secs: float) -> Array:
	# The card's own time for a frame, and frames a second, averaged
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for i in 10:
		await process_frame
	var total := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		await process_frame
		total += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		n += 1
	var fps := n / ((Time.get_ticks_usec() - t0) / 1000000.0)
	return [total / maxi(n, 1), fps]


func _memory() -> String:
	return "video %5.0f MB (textures %5.0f, meshes %5.0f)" % [
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB]


func _tex_info(tex: Texture2D) -> Dictionary:
	var img := tex.get_image()
	var bytes := img.get_data_size() if img else tex.get_width() * tex.get_height() * 4
	return {"bytes": bytes, "width": tex.get_width(), "height": tex.get_height(),
		"format": str(img.get_format()) if img else "?", "path": tex.resource_path}


func _collect(mat: Material, seen: Dictionary) -> void:
	# Every texture a material uses: RenderingServer.texture_debug_usage() isn't open to scripts, so the list comes
	# from the materials of what's in the place (textures only loaded for later aren't counted here).
	if mat == null or seen.has(mat):
		return
	seen[mat] = true
	var props: Array = []
	if mat is ShaderMaterial and mat.shader:
		for u in mat.shader.get_shader_uniform_list():
			props.append(mat.get_shader_parameter(u.name))
	else:
		for p in mat.get_property_list():
			if p.type == TYPE_OBJECT:
				props.append(mat.get(p.name))
	for v in props:
		if v is Texture2D and not seen.has(v):
			seen[v] = _tex_info(v)
		elif v is Material:
			_collect(v, seen)


func _texture_list() -> Array:
	var seen := {}
	for g in current_scene.find_children("*", "GeometryInstance3D", true, false):
		_collect(g.material_override, seen)
		if g is MeshInstance3D and g.mesh:
			for s in g.mesh.get_surface_count():
				_collect(g.get_active_material(s), seen)
		elif g is MultiMeshInstance3D and g.multimesh and g.multimesh.mesh:
			for s in g.multimesh.mesh.get_surface_count():
				_collect(g.multimesh.mesh.surface_get_material(s), seen)
	return seen.values().filter(func(v): return v is Dictionary)


func _textures() -> void:
	var list: Array = _texture_list()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("bytes", 0)) > int(b.get("bytes", 0)))
	var by_format := {}
	var total := 0
	for t in list:
		var f := str(t.get("format", "?"))
		by_format[f] = int(by_format.get(f, 0)) + int(t.get("bytes", 0))
		total += int(t.get("bytes", 0))
	print("   %d textures, %.0f MB. By format (Image.FORMAT_*): " % [list.size(), total / MB],
		", ".join(by_format.keys().map(func(k): return "%s %.0f MB" % [k, by_format[k] / MB])))
	for i in mini(30, list.size()):
		var t: Dictionary = list[i]
		print("   %6.1f MB  %5dx%-5d fmt %-3s %s" % [int(t.get("bytes", 0)) / MB, int(t.get("width", 0)),
			int(t.get("height", 0)), str(t.get("format", "?")), str(t.get("path", ""))])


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
	var settings := root.get_node("Settings")
	settings.tips = false
	root.get_node("Clock").set("pulls_home", false)
	var loading := root.get_node("Loading")
	loading.force_threaded = true
	var qualities := _arg("--qualities", "native,ultra,quality,balanced,performance").split(",")
	var secs := float(_arg("--secs", "4"))
	var shots := _arg("--shots", "")
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	print("GPU: ", RenderingServer.get_video_adapter_name(), "  window: ", DisplayServer.window_get_size(),
		"  lighting: ", settings.get("lighting"))
	for path in _places():
		loading.travel(path)
		var t0 := Time.get_ticks_msec()
		await process_frame
		while loading.busy and Time.get_ticks_msec() - t0 < 180000:
			await process_frame
		# Let the late merges and the read-ahead finish, so the memory is what you'd have playing
		var wait := Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < wait:
			await process_frame
		print("\n", path.get_file(), "  ", _memory())
		if "--textures" in OS.get_cmdline_user_args():
			_textures()
		for q in qualities:
			settings.render_quality = q
			settings.apply_render_quality(root)
			var m: Array = await _gpu_ms(secs)
			var row := "%-28s %-12s scale %4.2f  gpu %6.2f ms  %5.0f fps  %s" % [path.get_file(), q,
				settings.render_scale(), m[0], m[1], _memory()]
			print(row)
			rows.append(row)
			if shots != "":
				await process_frame
				root.get_texture().get_image().save_png(shots.path_join("%s_%s.png" % [path.get_file().get_basename(), q]))
	print("\n==== SUMMARY ====")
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
