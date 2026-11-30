extends SceneTree

# Builds res://scenes/quarters/<id>.tscn for the four clock quarters round the Void (scripts/quarters.gd): each a root
# with scripts/quarter_level.gd (its quarter_id set), an Entrance marker and the player. Everything in a quarter is
# made by quarter_level.gd when it loads, so changing a quarter means changing that script. Re-run this only if the
# scenes' three nodes need to change.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/build_quarters.gd

const IDS := ["midnight", "dawn", "noon", "dusk"]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/quarters"))
	for id in IDS:
		var root := Node3D.new()
		root.name = "%sQuarter" % str(id).capitalize()
		root.set_script(load("res://scripts/quarter_level.gd"))
		root.set("quarter_id", id)
		var entrance := Marker3D.new()
		entrance.name = "Entrance"
		entrance.position = Vector3(0, 1, 78)
		root.add_child(entrance)
		entrance.owner = root
		var player: Node3D = load("res://scenes/player/player.tscn").instantiate()
		player.name = "Player"
		player.position = Vector3(0, 1, 78)
		root.add_child(player)
		player.owner = root
		var scene := PackedScene.new()
		var out := "res://scenes/quarters/%s.tscn" % id
		print("SAVED ", out, " pack=", scene.pack(root), " save=", ResourceSaver.save(scene, out))
		root.free()
	quit()
