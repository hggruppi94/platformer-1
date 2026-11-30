# Test branch (Nov 30 2026): a boss's code-built look swapped for an AI-made one (Qwen pictures from the code-built
# boss, Pixal3D from front, side and back, tools/trellis_stages/static_remesh.py). The new model goes inside the node
# that held the old look, so whatever the fight does to that node (puffing up, squashing, bobbing, turning) it still
# does; the old pieces under it are hidden, never freed (some fights read them). Facing +Z, like every Visual.
# No class_name (load it with preload/load).


# root: the node the old look hangs under; glb: the new model; built: how tall the glb is built (metres);
# skip: children of root to leave alone (a ball it rolls up into, a meter). Returns the new model, or null.
# fit: "height" (as tall as the old look) or "length" (as long, front to back: a long low beast that sinks down
# while it sleeps would come out tiny by height).
static func swap(root: Node3D, glb: String, built: float, skip: Array = [], fit := "height") -> Node3D:
	if root == null or not ResourceLoader.exists(glb) or root.has_node("AI Look"):
		return null
	# the old look's size and middle in root's own space, so the new one stands just as big where it stood
	var box := AABB()
	var first := true
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.is_visible_in_tree() or _skipped(mi, root, skip):
			continue
		var bb := root.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	if root is MeshInstance3D:
		var own := (root as MeshInstance3D).get_aabb()
		box = own if first else box.merge(own)
		first = false
	if first:
		return null
	var model: Node3D = (load(glb) as PackedScene).instantiate()
	model.name = "AI Look"
	root.add_child(model)
	var k := box.size.y / built
	if fit == "length":
		var own := AABB()
		var any := false
		for m in model.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var bb := model.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			own = bb if not any else own.merge(bb)
			any = true
		if any and own.size.z > 0.01:
			k = box.size.z / own.size.z
	model.transform = Transform3D(Basis.from_scale(Vector3.ONE * k),
		Vector3(box.get_center().x, box.position.y, box.get_center().z))
	for c in root.get_children():
		if c != model and c is Node3D and not c is Label3D and not skip.has(c):     # (a sleepy "Zzz" stays)
			(c as Node3D).visible = false
	if root is VisualInstance3D:
		(root as VisualInstance3D).layers = 0      # its own mesh stops being drawn; its children are the new look
	return model


static func _skipped(n: Node, root: Node, skip: Array) -> bool:
	while n != null and n != root:
		if skip.has(n):
			return true
		n = n.get_parent()
	return false
