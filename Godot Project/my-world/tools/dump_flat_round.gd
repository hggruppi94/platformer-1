extends SceneTree

# Prints how far the flat ground reaches round a building's walls on each side (5 Dec 2026, tools/refit_walls.py):
# an AI-made model may stand out past its walls only as far as the ground stays flat, or test_earth finds it built on
# the rolling hills. Runs headless:  godot --headless --script res://tools/dump_flat_round.gd -- ["Fire Station" ...]
# With no names it does every Stars Hollow building that gets a model and writes models/buildings/flat_round.json,
# which tools/refit_walls.py reads for how far each model may reach on each side.

const EarthLand := preload("res://scripts/earth_land.gd")
const Models := preload("res://scripts/building_models.gd")


func _init() -> void:
	var names := OS.get_cmdline_user_args()
	var write := names.is_empty()
	if write:
		names = PackedStringArray(Models.SCENES["res://scenes/earth/earth.tscn"])
	var all := {}
	var scene := (load("res://scenes/earth/earth.tscn") as PackedScene).instantiate()
	for n in names:
		var g := scene.find_child(n, true, false) as Node3D
		if g == null:
			print("FLAT ", n, " not found")
			continue
		var b := Models.box_of(g)
		var s: Vector3 = b.size
		var xf := _global(g)
		var out := {}
		# Walk out from the middle of each wall (and its two ends) until the ground starts to roll
		for side in [["front", Vector3(0, 0, 1), Vector3(1, 0, 0), s.z / 2, s.x / 2], ["back", Vector3(0, 0, -1), Vector3(1, 0, 0), s.z / 2, s.x / 2],
				["right", Vector3(1, 0, 0), Vector3(0, 0, 1), s.x / 2, s.z / 2], ["left", Vector3(-1, 0, 0), Vector3(0, 0, 1), s.x / 2, s.z / 2]]:
			var reach := 99.0
			for f in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var d := 0.0
				while d < 12.0:
					var p: Vector3 = xf * ((side[1] as Vector3) * (side[3] + d) + (side[2] as Vector3) * side[4] * f)
					if EarthLand.rolls(p.x, p.z) > 0.05:
						break
					d += 0.25
				reach = minf(reach, d)
			out[side[0]] = reach
		print("FLAT ", n, " ", out)
		all[n] = out
		# And the model's own box (as test_earth's built-on check sees it): which of its corners and edges roll
		var file := Models.model_path("res://scenes/earth/earth.tscn", n)
		if ResourceLoader.exists(file):
			var m := (load(file) as PackedScene).instantiate() as Node3D
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				var lb := (mi as MeshInstance3D).get_aabb()
				var t := xf * _global(mi as Node3D)
				for fx in [0.0, 0.5, 1.0]:
					for fz in [0.0, 0.5, 1.0]:
						var lp := lb.position + Vector3(lb.size.x * fx, 0.0, lb.size.z * fz)
						var p := t * lp
						if EarthLand.rolls(p.x, p.z) > 0.05:
							print("ROLLS ", n, " model corner ", lp, " rolls ", EarthLand.rolls(p.x, p.z))
			m.free()
	scene.free()
	if write:
		var fa := FileAccess.open("res://models/buildings/flat_round.json", FileAccess.WRITE)
		fa.store_string(JSON.stringify(all, "  ", true))
		fa.close()
		print("WROTE res://models/buildings/flat_round.json")
	quit()


func _global(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var p: Node = n
	while p != null:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
