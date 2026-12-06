extends SceneTree

# Writes the box of each building that gets an AI-made model (scripts/building_models.gd): its walls' size, its
# doorway, and whether you walk in. tools/fit_building.py (Blender) reads it to scale each model to its building and
# cut the doorway through it, so the model fits where the old walls were and nothing in town moves.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/dump_buildings.gd
#
# Writes res://models/buildings/boxes.json.

const BUILDING_MODELS := preload("res://scripts/building_models.gd")
const OUT := "res://models/buildings/boxes.json"


func _initialize() -> void:
	var boxes := {}
	for scene_path in BUILDING_MODELS.SCENES:
		var s := (load(scene_path) as PackedScene).instantiate()
		for n in BUILDING_MODELS.SCENES[scene_path]:
			var g := s.find_child(n, true, false) as Node3D
			var b := BUILDING_MODELS.box_of(g) if g else {}
			if b.is_empty():
				print("NO BOX ", n)
				continue
			var size: Vector3 = b.size
			var door: Vector2 = b.door_size
			var at: Vector3 = b.door_at
			boxes[BUILDING_MODELS.model_path(scene_path, n)] = {"building": n, "kind": b.kind,
				"size": [size.x, size.y, size.z], "door": [door.x, door.y], "door_at": [at.x, at.y, at.z]}
			print("%s %s" % [n, b])
		s.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(boxes, " ", true))
	f.close()
	print("WROTE ", OUT, " (", boxes.size(), " buildings)")
	quit()
