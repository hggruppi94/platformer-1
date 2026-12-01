extends SceneTree

# How often each model is seen in the game (Dec 1 2026: Hayden wants every asset redone with the AI pipeline, and how
# many triangles a remade one can have depends on how many copies are drawn). It loads every place, lets the detail
# pipeline dress it, and counts the drawn copies of each .glb: a MeshInstance3D from it counts one, a MultiMesh
# counts its instances, and an instanced .glb scene (a character) counts one. Old pieces hidden by the detail swap
# (render layers 0) aren't counted. Writes a JSON of {glb name: {"copies": n, "places": {place: n}}}.
#   godot --headless --path "Godot Project/my-world" --script res://tools/count_asset_use.gd -- <out.json>
# Run it in the test copy (its override.cfg gives it its own user folder): it never loads or writes a save.

const MAIN := ["res://scenes/earth/earth.tscn", "res://scenes/town/town.tscn", "res://scenes/school/school.tscn",
	"res://scenes/secret_garden/secret_garden.tscn", "res://scenes/scary_world/scary_world.tscn"]
const FOLDERS := ["res://scenes/portal_worlds", "res://scenes/bosses", "res://scenes/races", "res://scenes/quarters",
	"res://scenes/interiors"]
const SETTLE := 5.0

var counts := {}


func _initialize() -> void:
	create_timer(2400.0, true, false, true).timeout.connect(func() -> void:
		print("TIMED OUT")
		_write()
		quit(1))
	_run.call_deferred()


func _places() -> Array:
	var out := MAIN.duplicate()
	for d in FOLDERS:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".tscn"):
				out.append(d + "/" + f)
	return out


func _run() -> void:
	var game := root.get_node("Game")
	game.hold_saves = true
	game.needs_creator = false
	root.get_node("Settings").tips = false
	root.get_node("Clock").set("pulls_home", false)
	for place in _places():
		var err := change_scene_to_file(place)
		if err != OK:
			print("SKIP ", place)
			continue
		await create_timer(SETTLE).timeout
		var scene := current_scene
		if scene == null:
			continue
		var before := counts.size()
		_count(scene, place.get_file().get_basename())
		print("PLACE ", place, " models now ", counts.size(), " (+", counts.size() - before, ")")
	_write()
	quit(0)


func _glb_of(res: Resource) -> String:
	# An imported model's meshes live in .godot/imported/<name>.glb-<hash>.scn, so the .glb's name is in the path.
	if res == null:
		return ""
	var p := res.resource_path
	var i := p.find(".glb")
	if i < 0:
		return ""
	var head := p.substr(0, i + 4)
	return head.get_file()


func _add(glb: String, place: String, n: int) -> void:
	if glb == "" or n <= 0:
		return
	if not counts.has(glb):
		counts[glb] = {"copies": 0, "places": {}}
	counts[glb]["copies"] += n
	counts[glb]["places"][place] = int(counts[glb]["places"].get(place, 0)) + n


func _count(node: Node, place: String) -> void:
	if node is Node3D and not (node as Node3D).visible:
		return
	if node.scene_file_path.ends_with(".glb"):
		_add(node.scene_file_path.get_file(), place, 1)
		return
	if node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm and (node as VisualInstance3D).layers != 0:
			var n := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			_add(_glb_of(mm.mesh), place, n)
	elif node is MeshInstance3D:
		if (node as VisualInstance3D).layers != 0:
			_add(_glb_of((node as MeshInstance3D).mesh), place, 1)
	for c in node.get_children():
		_count(c, place)


func _write() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://asset_use.json"
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(counts, " "))
	f.close()
	print("WROTE ", out, " ", counts.size(), " models")
