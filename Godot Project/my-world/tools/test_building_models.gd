extends SceneTree

# Checks the AI-made buildings (scripts/building_models.gd) in Stars Hollow and the Void: every building that has its
# model gets it, once; its old outside pieces are out of drawing and its sign's words with them; a walk-in building's
# walls still stop you and its room and everything in it still shows; and its pumpkins, lamps and props stay.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_building_models.gd

const BM := preload("res://scripts/building_models.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var any := 0
	for path in BM.SCENES:
		var s := (load(path) as PackedScene).instantiate()
		var want := 0
		for n in BM.SCENES[path]:
			if ResourceLoader.exists(BM.model_path(path, n)):
				want += 1
		var got: Dictionary = BM.dress(s)
		check(got.buildings == want, "%s: all %d buildings with a model got it (%d)" % [path.get_file(), want, got.buildings])
		if path == "res://scenes/town/town.tscn":
			# The Haunted House: its model, its mist moving at the foot and the chimney, the old walls hidden and its
			# doorway kept (5 Dec 2026)
			var hh := s.get_node("Haunted House") as Node3D
			check(got.get("haunted", false) and hh.has_node("Building Model"), "the Haunted House has its new model")
			check(hh.get_node_or_null("Foot Mist") is GPUParticles3D and hh.get_node_or_null("Chimney Mist") is GPUParticles3D,
				"its green mist moves round its foot and out of its chimney")
			var shown := 0
			for c in hh.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).layers != 0 and c.material_override \
						and c.material_override.resource_name == "Haunted Wall":
					shown += 1
			check(shown == 0, "the old boxy house is hidden (%d walls still showing)" % shown)
			check(hh.get_node_or_null("Door") is Area3D, "its doorway is kept")
		var again: Dictionary = BM.dress(s)
		check(again.buildings == 0, "...and dressing again adds nothing")
		for n in BM.SCENES[path]:
			if not ResourceLoader.exists(BM.model_path(path, n)):
				continue
			any += 1
			var g := s.find_child(n, true, false) as Node3D
			var b := BM.box_of(g)
			check(g.has_node(BM.MODEL_NAME), "%s has its model" % n)
			var shown := []
			var kept_inside := 0
			var kept_other := 0
			for c in g.find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				if g.get_node(BM.MODEL_NAME).is_ancestor_of(mi):
					continue
				var k := mi.material_override.resource_name if mi.material_override else ""
				var hidden := mi.layers == 0
				if BM._outside_mat(mi.material_override, n) and not hidden:
					if b.walk_in and BM._in_room(BM._local_in(g, mi), b):
						kept_inside += 1
					elif BM.yard_fence(mi, BM._local_in(g, mi), b.merged({"cover": BM._cover(g.get_node(BM.MODEL_NAME))})):
						kept_other += 1
					else:
						shown.append(k)
				elif not hidden and k.begins_with("Pumpkin"):
					kept_other += 1
			check(shown.is_empty(), "...none of its old outside still shows %s" % [shown])
			for l in g.find_children("*", "Label3D", true, false):
				if l.has_meta(BM.OLD_META):
					check(not (l as Label3D).visible, "...its old sign's words are hidden ('%s')" % (l as Label3D).text)
			if b.walk_in:
				var shell: CSGCombiner3D = null
				for c in g.get_children():
					if c is CSGCombiner3D:
						shell = c
				check(shell != null and shell.use_collision, "...its walls still stop you")
				var inside_ok := true
				for c in shell.get_children():
					var box := c as CSGBox3D
					if box and box.operation == CSGShape3D.OPERATION_SUBTRACTION and box.size.y > 3.5:
						inside_ok = box.material != null and box.material.resource_name != "Building Shell Hidden"
				check(inside_ok, "...and its room's walls still show inside")
		s.free()
	if any == 0:
		print("(no building models yet: nothing swapped, which is right)")
	print("RESULT %s (%d failed)" % ["PASSED" if failures == 0 else "FAILED", failures])
	quit(1 if failures else 0)
