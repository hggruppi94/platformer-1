extends SceneTree

# Writes tools/earth_built.json: the footprint (x0, z0, x1, z1) of everything built in Stars Hollow: every building,
# street, yard, fence, lamp, rail, bench and stall, plus what the town's helpers put down as it loads (the notice
# board, shop counters...). tools/make_earth_relief.py keeps the ground flat under all of it, so the real hills of
# Washington, Connecticut only rise in the open ground and nothing built has to move.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/dump_earth_built.gd
#   python tools/make_earth_relief.py
#
# What counts as built is what test_earth's "nothing built on the rolling ground" check looks at: every mesh under
# 80 m across, except the ground itself, the trees and leaves (they follow the ground), the far hills, the edge, the
# sky and the people.

const EARTH := "res://scenes/earth/earth.tscn"
const OUT := "res://tools/earth_built.json"
const SKIP := ["Land", "Autumn Trees", "Far Hills", "Edge", "Sky", "Townsfolk", "Player"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(EARTH)
	for i in 600:
		await process_frame
		if current_scene and current_scene.scene_file_path == EARTH:
			break
	for i in 60:                                       # let the helpers that place things on load have their go
		await process_frame
	var rects := []
	_walk(current_scene, rects)
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify({"rects": rects}))
	f.close()
	print("wrote %s: %d footprints" % [OUT, rects.size()])
	quit(0)


func _walk(n: Node, out: Array) -> void:
	if n.name in SKIP or n is CharacterBody3D:
		return
	if n is VisualInstance3D and not n is MultiMeshInstance3D and not n is Light3D:
		var bb: AABB = (n as Node3D).global_transform * (n as VisualInstance3D).get_aabb()
		if bb.size.x < 80.0 and bb.size.z < 80.0 and bb.size.length() > 0.01:
			out.append([snappedf(bb.position.x, 0.1), snappedf(bb.position.z, 0.1), snappedf(bb.end.x, 0.1), snappedf(bb.end.z, 0.1)])
	for c in n.get_children():
		_walk(c, out)
