extends SceneTree

# Pictures and frame times for the asset remake pilot (Dec 1 2026: Hayden, "redo everything with our new asset creation
# pipeline"). Run it once with the old props in place and once with the remade ones copied over them:
#   godot --path "Godot Project/my-world" --script res://tools/capture_asset_pilot.gd -- <folder> <tag> <glb>:<scene> ...
# For each <glb> (a file name under models/props) it loads <scene>, lets the detail pipeline dress it, finds the first
# drawn copy of that model and takes a picture of it from in front and a little above (<folder>/<tag>_<glb>.png). Then
# two busy spots, Stars Hollow's green and the Void's Market, have their frame time measured over 6 s with no vsync
# and no frame cap (<folder>/<tag>_perf.json). Needs a window. Runs in the test copy (its own user folder, no save).

const SETTLE := 6.0
var out_dir := ""
var tag := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	tag = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	create_timer(1800.0, true, false, true).timeout.connect(func() -> void: quit(1))
	_run.call_deferred(args.slice(2))


func _run(jobs: Array) -> void:
	var game := root.get_node("Game")
	game.hold_saves = true
	game.needs_creator = false
	root.get_node("Settings").tips = false
	root.get_node("Clock").set("pulls_home", false)
	for j in jobs:
		var glb: String = j.get_slice(":", 0)
		var scene: String = j.substr(glb.length() + 1)
		if change_scene_to_file(scene) != OK:
			print("NO SCENE ", scene)
			continue
		await create_timer(SETTLE).timeout
		var hit := _find(current_scene, glb)
		if hit.is_empty():
			print("NOT FOUND ", glb, " in ", scene)
			continue
		await _shoot(hit, out_dir + "/" + tag + "_" + glb.get_basename() + ".png")
	var perf := {}
	for spot in [["street_lamp.glb", "res://scenes/earth/earth.tscn"], ["market_stall_fruit.glb", "res://scenes/town/town.tscn"]]:
		change_scene_to_file(spot[1])
		await create_timer(SETTLE).timeout
		var hit := _find(current_scene, spot[0])
		if hit.is_empty():
			continue
		_place(hit, 3.5)
		perf[spot[1].get_file().get_basename()] = await _frames()
	var f := FileAccess.open(out_dir + "/" + tag + "_perf.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(perf, " "))
	f.close()
	print("PERF ", perf)
	quit(0)


func _glb_of(res: Resource) -> String:
	if res == null:
		return ""
	var p := res.resource_path
	var i := p.find(".glb")
	return p.substr(0, i + 4).get_file() if i >= 0 else ""


func _find(node: Node, glb: String) -> Dictionary:
	# The first drawn copy of the model: where it stands and how big it is
	if node is Node3D and not (node as Node3D).visible:
		return {}
	if node is MultiMeshInstance3D and (node as VisualInstance3D).layers != 0:
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm and _glb_of(mm.mesh) == glb and mm.instance_count > 0:
			var xf: Transform3D = (node as Node3D).global_transform * mm.get_instance_transform(mm.instance_count / 2)
			var box := xf * mm.mesh.get_aabb()
			return {"at": box.get_center(), "size": box.size, "basis": xf.basis}
	elif node is MeshInstance3D and (node as VisualInstance3D).layers != 0:
		var mi := node as MeshInstance3D
		if _glb_of(mi.mesh) == glb:
			var box := mi.global_transform * mi.mesh.get_aabb()
			return {"at": box.get_center(), "size": box.size, "basis": mi.global_transform.basis}
	for c in node.get_children():
		var r := _find(c, glb)
		if not r.is_empty():
			return r
	return {}


func _place(hit: Dictionary, k: float) -> void:
	var cam := Camera3D.new()
	current_scene.add_child(cam)
	var size: Vector3 = hit.size
	var r := maxf(maxf(size.x, size.y), size.z)
	# in front of the prop (its own +Z), a little to the side and above
	var fwd: Vector3 = (hit.basis as Basis).z.normalized()
	fwd.y = 0
	if fwd.length() < 0.1:
		fwd = Vector3(0, 0, 1)
	fwd = fwd.normalized().rotated(Vector3.UP, 0.45)
	cam.global_position = hit.at + fwd * (r * k + 1.0) + Vector3.UP * (r * 0.35 + 0.6)
	cam.look_at(hit.at, Vector3.UP)
	cam.fov = 55
	cam.make_current()
	for p in get_nodes_in_group("player"):
		if p is Node3D:
			(p as Node3D).visible = false


func _shoot(hit: Dictionary, path: String) -> void:
	_place(hit, 1.6)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _frames() -> Dictionary:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for i in 60:
		await process_frame
	var times := []
	var t := Time.get_ticks_usec()
	while times.size() < 4000:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - t) / 1000.0)
		t = now
		if times.reduce(func(a, b): return a + b, 0.0) > 6000.0:
			break
	times.sort()
	var avg: float = times.reduce(func(a, b): return a + b, 0.0) / times.size()
	return {"avg_ms": snappedf(avg, 0.01), "p95_ms": snappedf(times[int(times.size() * 0.95)], 0.01),
		"frames": times.size(), "draw_calls": RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
