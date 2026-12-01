extends SceneTree

# A walk from the town up the Moonpass into the Midnight Quarter, one picture per step, for a GIF.
#   godot --path ... --script res://tools/capture_moonpass_gif.gd -- <folder>

const SAVE := "user://save.json"
const BACKUP := "user://save.moonpass_gif_backup.json"
const TOWN := "res://scenes/town/town.tscn"
const ROUTE := [Vector3(-14, 0, -190), Vector3(-18, 0, -230), Vector3(-18, 0, -250), Vector3(-18, 0, -264),
	Vector3(-17.5, 0, -280), Vector3(-19, 0, -298), Vector3(-20, 0, -318), Vector3(-20, 0, -338)]
const FRAMES := 150

var out_dir := "user://moonpass_gif"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(800, 450))
	_run.call_deferred()


func _point(t: float) -> Vector3:
	var f := clampf(t, 0.0, 0.9999) * (ROUTE.size() - 1)
	var i := int(f)
	var k := f - i
	var p0: Vector3 = ROUTE[maxi(i - 1, 0)]
	var p1: Vector3 = ROUTE[i]
	var p2: Vector3 = ROUTE[i + 1]
	var p3: Vector3 = ROUTE[mini(i + 2, ROUTE.size() - 1)]
	return p1.cubic_interpolate(p2, p0, p3, k)


func _ground(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 80, 0), at - Vector3(0, 80, 0))
	var r := (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return r.position.y if r else 0.0


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	var game := root.get_node("Game")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	root.get_node("Settings").no_damage = true
	root.get_node("Quests").state["first_night"] = {"step": 99, "since_day": 1, "done": true}
	root.get_node("Quarters").counting = false
	for w in root.get_node("Portals").WORLDS:
		if not root.get_node("Portals").is_open(str(w.id)):
			root.get_node("Portals").quakes.append(str(w.id))
	root.get_node("Clock").pulls_home = false
	root.get_node("Clock").on_earth = false
	root.get_node("Clock").set_time(3, 13 * 60.0, true)
	change_scene_to_file(TOWN)
	for i in 30:
		await process_frame
	var town := current_scene as Node3D
	var p := town.find_child("Player", true, false) as CharacterBody3D
	(p.get_node("HUD") as CanvasLayer).visible = false
	p.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var st := town.get_node("Quarter Stream Midnight")
	var cam := Camera3D.new()
	cam.fov = 65
	cam.far = 900.0
	town.add_child(cam)
	cam.make_current()
	# Let the quarter be read and built before the walk, so the GIF shows the world as you'd see it walking up
	p.global_position = Vector3(-20, 2, -170)
	var t0 := Time.get_ticks_msec()
	while not st.is_built() and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	for f in FRAMES:
		var t := float(f) / (FRAMES - 1)
		var at := _point(t)
		at.y = _ground(at) + 2.4
		var ahead := _point(minf(t + 0.06, 1.0))
		ahead.y = _ground(ahead) + 2.6
		if t > 0.9:
			ahead = ahead.lerp(Vector3(-20, at.y + 5.0, -370), (t - 0.9) * 10.0)
		p.global_position = Vector3(at.x, at.y - 1.0, at.z)
		cam.global_position = at
		cam.look_at(ahead + Vector3(0, 0.001, 0))
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out_dir.path_join("f%03d.png" % f))
		print("FRAME ", f)
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	quit()
