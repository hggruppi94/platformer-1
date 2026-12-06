extends RefCounted

# AI-made buildings (4 Dec 2026: Hayden's picks, "town hall 4, door from 1, roof from 1" and the rest). Each Stars Hollow
# shop and home and each of the Void's domed buildings he picked has a model made from his picture (Qwen picture,
# image-to-3D, tools/fit_building.py), and at load time it's put over the builder's building, the way detail_props.gd
# swaps the props.
#
# Only how the outside looks changes. Every building keeps its collision, its doorway, its rooms and everything in
# them, its lights, its markers and its name, so tests, routines and the map all work as before:
#   - The old outside pieces (its walls, roof, door, windows, trim, awning and sign board, and their sign's words) are
#     taken out of drawing (render layers 0, meta "detail_prop_old"), like the swapped props.
#   - A walk-in building's hollow walls (a CSG shell, which is also its collision) keep their insides; their outside
#     faces get an invisible material, so from outside you see the model and from inside the room you always did.
#     The model has the doorway cut through it (tools/fit_building.py), where the shell's doorway is.
#   - Its own pieces that aren't the building (pumpkins, lamps, flags, props, the fire truck) stay as they are.
# The model's file was made fitted to the building already (in its own space: the front faces +Z, the ground at 0),
# from the box tools/dump_buildings.gd writes, so here it just goes in at the building's middle.
#
# AI-made models skip the baked-detail step (Hayden, 3 Dec 2026): their painted look is the detail.

const WATCH := preload("res://scripts/batch_watch.gd")
const HAUNTED := preload("res://scripts/haunted_house.gd")
const OLD_META := "detail_prop_old"
const MODEL_NAME := "Building Model"
const DIR := "res://models/buildings/"

# Which buildings, in which scene, and where their model lives (DIR + place folder + snake_case name + ".glb")
const SCENES := {
	"res://scenes/earth/earth.tscn": ["Earth Town Hall", "Bakery", "Toy Shop", "Fire Station", "Hardware Store", "School",
		"Hollow Diner", "Maple Inn", "Corner Market", "Bookshop", "My Home", "Blastoff House", "Dance Studio", "Library"],
	"res://scenes/town/town.tscn": ["Town Hall", "Potion Shop", "Observatory", "Nina's House"],
}
const PLACE := {"res://scenes/earth/earth.tscn": "stars_hollow", "res://scenes/town/town.tscn": "void_town"}
# A walk-in room's walls are this thick (tools/build_earth.gd _walk_in, _my_home: the hollow is 0.6 m smaller)
const WALL := 0.3
# Materials that are the building's own outside (besides "Wall <name>", "Roof <name>" and "Awning <name> ...")
const OUTSIDE := ["Front Door", "Warm Window", "Home Trim", "Sign Board", "Steeple", "Steeple Roof", "Vine Trellis",
	"Vine Leaf", "Station Door", "Door Line", "Gazebo White", "Dome Trim", "Window", "Door", "Barn Red", "Barn Trim",
	"Barn Roof"]

static var _invisible: StandardMaterial3D


static func model_path(scene_path: String, building: String) -> String:
	return DIR + PLACE.get(scene_path, "") + "/" + building.replace("'", "").replace("&", "and").to_snake_case() + ".glb"


static func dress(scene: Node) -> Dictionary:
	# Swaps every building in this scene that has its model. Returns {"buildings": how many, "hidden": old pieces}.
	var got := {"buildings": 0, "hidden": 0}
	var path := scene.scene_file_path
	if not SCENES.has(path):
		return got
	for n in SCENES[path]:
		var file := model_path(path, n)
		if not ResourceLoader.exists(file):
			continue
		var g := scene.find_child(n, true, false) as Node3D
		if g == null or g.has_node(MODEL_NAME):
			continue
		var b := box_of(g)
		if b.is_empty():
			continue
		var model := (load(file) as PackedScene).instantiate() as Node3D
		model.name = MODEL_NAME
		# A white picket fence past the model's own footprint is the yard's, not the building's (the Blastoffs' fence,
		# 5 Dec 2026, once their house's room shrank inside its model), so it stays
		b["cover"] = _cover(model)
		got.hidden += _hide_outside(g, b)
		g.add_child(model)
		got.buildings += 1
	# The Haunted House isn't a box with walls (it's the builder's solid house), so it has its own swap, with its mist
	if path == "res://scenes/town/town.tscn":
		got["haunted"] = HAUNTED.dress(scene)
	return got


static func box_of(g: Node3D) -> Dictionary:
	# The building's walls, in its own space: {size, walk_in, door_size, door_at, kind}, or {} if it isn't one
	var name := String(g.name)
	for c in g.get_children():
		if c is CSGCombiner3D:
			var outer: CSGBox3D = null
			var door: CSGBox3D = null
			for s in c.get_children():
				var box := s as CSGBox3D
				if box == null:
					continue
				if box.operation == CSGShape3D.OPERATION_UNION and outer == null:
					outer = box
				elif box.operation == CSGShape3D.OPERATION_SUBTRACTION and (box.size.y < 3.5 or c.get_child(0) is CSGPolygon3D):
					# (the barn's big doors are taller than a shop's; its hollow is the outline, so its only box is the doorway)
					door = box
			# The dance studio's barn is a gambrel outline pushed out along its depth (a CSGPolygon3D, tools/
			# build_earth.gd _dance_studio), not a box: its walls are the outline's width, the height its walls rise
			# to before the roof starts (the outline's third point), and its depth. The roof above counts as reach.
			var size := outer.size if outer else Vector3.ZERO
			for s in c.get_children():
				var poly := s as CSGPolygon3D
				if outer == null and poly and poly.operation == CSGShape3D.OPERATION_UNION and poly.polygon.size() > 2:
					var xs := 0.0
					for p in poly.polygon:
						xs = maxf(xs, absf(p.x))
					size = Vector3(xs * 2.0, poly.polygon[2].y, poly.depth)
			if size != Vector3.ZERO:
				var b := {"kind": "walk_in", "size": size, "walk_in": true, "door_size": Vector2.ZERO,
					"door_at": Vector3.ZERO}
				if door:
					b.door_size = Vector2(door.size.x, door.size.y)
					b.door_at = door.position
				return b
	for c in g.get_children():
		var mi := c as MeshInstance3D
		if mi and mi.mesh is BoxMesh and mi.material_override and mi.material_override.resource_name == "Wall " + name:
			return {"kind": "shop", "size": (mi.mesh as BoxMesh).size, "walk_in": false, "door_size": Vector2.ZERO,
				"door_at": Vector3.ZERO}
	for c in g.get_children():
		var mi := c as MeshInstance3D
		if mi and mi.mesh is SphereMesh:
			var r := (mi.mesh as SphereMesh).radius
			return {"kind": "dome", "size": Vector3(r * 2.0, r, r * 2.0), "walk_in": false, "door_size": Vector2.ZERO,
				"door_at": Vector3.ZERO}
	return {}


static func _outside_mat(m: Material, building: String) -> bool:
	if m == null:
		return false
	var k := m.resource_name
	return k == "Wall " + building or k == "Roof " + building or k.begins_with("Awning " + building) \
		or k.begins_with("Dome ") or k in OUTSIDE


static func _in_room(at: Vector3, b: Dictionary) -> bool:
	# Inside a walk-in building's room (its own space), where everything stays
	var s: Vector3 = b.size
	return absf(at.x) < s.x / 2.0 - WALL + 0.05 and absf(at.z) < s.z / 2.0 - WALL + 0.05 and at.y < s.y - WALL


static func _hide_outside(g: Node3D, b: Dictionary) -> int:
	var name := String(g.name)
	var hidden := 0
	var boards: Array[Vector3] = []
	for c in g.find_children("*", "", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.has_meta(OLD_META) or not _outside_mat(mi.material_override, name):
			continue
		var at := _local_in(g, mi)
		if b.walk_in and _in_room(at, b):
			continue
		if yard_fence(mi, at, b):
			continue
		WATCH.set_layers(mi, 0)
		mi.set_meta(OLD_META, true)
		hidden += 1
		if mi.material_override.resource_name == "Sign Board":
			boards.append(at)
	# The words on the hidden sign boards go with them
	for c in g.find_children("*", "Label3D", true, false):
		var l := c as Label3D
		var at := _local_in(g, l)
		for p in boards:
			if at.distance_to(p) < 0.6:
				l.visible = false
				l.set_meta(OLD_META, true)
				hidden += 1
				break
	# A walk-in shell's outside faces: invisible, so the model shows and the room inside stays
	if b.walk_in:
		for c in g.get_children():
			if c is CSGCombiner3D:
				for s in c.get_children():
					var box := s as CSGBox3D
					if box and box.material and box.material.resource_name.begins_with("Wall ") \
							and box.material.resource_name != "Wall Inside":
						box.material = _clear()
					# The barn's outline (its outside is barn red; its hollow inside keeps the planks)
					var poly := s as CSGPolygon3D
					if poly and poly.operation == CSGShape3D.OPERATION_UNION and poly.material \
							and poly.material.resource_name == "Barn Red":
						poly.material = _clear()
	return hidden


static func yard_fence(mi: MeshInstance3D, at: Vector3, b: Dictionary) -> bool:
	# A low white piece (a picket fence's) standing past the model's footprint
	if not b.has("cover") or mi.material_override == null or mi.material_override.resource_name != "Gazebo White" \
			or at.y > 1.3:
		return false
	var c: AABB = b.cover
	return not c.grow(0.3).has_point(Vector3(at.x, c.get_center().y, at.z))


static func _cover(model: Node3D) -> AABB:
	# The model's footprint and height, in its building's space (it goes in at the building's middle, unturned)
	var box := AABB()
	var first := true
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var a := _xform_of(model, mi) * mi.get_aabb()
		box = a if first else box.merge(a)
		first = false
	return box


static func _xform_of(top: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != top:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _local_in(g: Node3D, n: Node3D) -> Vector3:
	# n's position in g's space, worked out by hand (the scene may not be in the tree yet)
	var t := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != g:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t.origin


static func _clear() -> StandardMaterial3D:
	if _invisible == null:
		_invisible = StandardMaterial3D.new()
		_invisible.resource_name = "Building Shell Hidden"
		_invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_invisible.albedo_color = Color(1, 1, 1, 0)
		_invisible.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _invisible
