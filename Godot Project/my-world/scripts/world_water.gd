extends Node

# The Secret Garden's water in every world (Dec 2 2026: Hayden, "Dont forget the bodies of water. I really like the water
# in the secret garden, can we carry that over to the other worlds with their color palletes"). No class_name: load it.
#
# Every flat water surface a place draws with a plain see-through material (the Void's lake, Willow Pond and Whisper
# Creek, the pools of the sunken secrets, Rhythm Springs' sea, lagoons, creek and springs, the Tide Reef's pools,
# Glenmoor's loch, fountains, puddles...) gets scripts/garden_water.gdshader instead: clear in the shallows, deep in the
# middle, little ripples, a soft pale line along the shore. Its colours come from the water's own colour, so each world
# keeps its palette (the Void's acid-green lake, the lagoons' turquoise, the hot springs' pink), and each place adds a
# few glints of its own light (PLACES). WorldDetail calls dress() as a place loads and check() for water put in later
# (a pool, the tide coming in).
#
# The old material stays the "source" (meta "water_source" on the mesh): a "World Water" node in the scene copies its
# colour across whenever it changes, so anything that recolours water (Stars Hollow's seasons icing Willow Pond, the Tide
# Reef's tide) still works. Swamps, bogs, goo, ice, lava and falling water keep their own looks.

const SHADER := preload("res://scripts/garden_water.gdshader")

# Material names that are water. A mesh called one of NODE_NAMES with an unnamed see-through plain material counts too
# (the sunken pools' "Surface").
const NAMES := ["Water", "Pond Water", "Lake", "Lagoon Water", "Tide Water", "Loch Water", "Pool Water", "Marsh Water",
	"Cool Water", "Hot Water", "Creek Water", "Crater Lake", "Spring Water", "Fountain Water", "Bath Water",
	"Puddle Water", "Stream", "Slide Water", "Garden Water", "Sea"]
const NODE_NAMES := ["Surface", "Water", "Pond Surface", "Pool Surface", "Water Surface"]
const NOT := ["swamp", "bog", "goo", "gloop", "ice", "lava", "poison", "murk", "spray", "falling", "mist", "slime"]

# Each place's glint colour and how bright (the light that lives there). Places not listed get the Void's teal.
const PLACES := {
	"res://scenes/earth/earth.tscn": [Color(1.0, 0.9, 0.62), 0.5],
	"res://scenes/town/town.tscn": [Color(0.5, 1.0, 0.86), 0.8],
	"res://scenes/school/school.tscn": [Color(0.75, 0.82, 1.0), 0.6],
	"res://scenes/portal_worlds/rhythm_springs.tscn": [Color(1.0, 0.85, 0.45), 0.7],
	"res://scenes/portal_worlds/tide_reef.tscn": [Color(0.55, 0.95, 1.0), 0.8],
	"res://scenes/portal_worlds/glenmoor.tscn": [Color(0.75, 0.85, 1.0), 0.5],
	"res://scenes/portal_worlds/lanternmoor.tscn": [Color(1.0, 0.75, 0.4), 0.9],
	"res://scenes/portal_worlds/dark_hollow.tscn": [Color(0.65, 0.6, 1.0), 0.9],
	"res://scenes/portal_worlds/shard_isle.tscn": [Color(0.75, 1.0, 0.95), 0.9],
	"res://scenes/portal_worlds/rootmind.tscn": [Color(0.85, 1.0, 0.5), 0.7],
	"res://scenes/portal_worlds/frozen_moment.tscn": [Color(0.8, 0.95, 1.0), 0.7],
	"res://scenes/portal_worlds/far_future.tscn": [Color(1.0, 0.45, 0.9), 0.8],
	"res://scenes/secret_garden/secret_garden.tscn": [Color(0.9, 1.0, 0.85), 0.0],
}
const DEFAULT_GLINT := [Color(0.5, 1.0, 0.86), 0.7]

var _pairs: Array = []        # [mesh, water material, last source colour]
var _wait := 0.0


static func dress(scene: Node) -> int:
	# Every water surface in the place. Returns how many it changed (tests read it).
	var n := 0
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		n += check(mi)
	return n


static func check(node: Node) -> int:
	if not (node is MeshInstance3D) or node.has_meta("world_water"):
		return 0
	var mi := node as MeshInstance3D
	if mi.mesh == null or not mi.is_inside_tree():
		return 0
	var box := mi.get_aabb()
	var size := box.size * mi.global_transform.basis.get_scale().abs()
	# Water lies flat: much wider than it is deep (a pool's surface, never its wall or a falling sheet)
	if size.y > 0.25 * minf(size.x, size.z) or maxf(size.x, size.z) < 0.6:
		return 0
	var scene := mi.get_tree().current_scene
	if scene == null:
		return 0
	var n := 0
	if mi.material_override:
		if _is_water(mi, mi.material_override):
			_swap(scene, mi, -1, mi.material_override as StandardMaterial3D)
			n += 1
	else:
		for k in mi.mesh.get_surface_count():
			var m := mi.get_active_material(k)
			if m and _is_water(mi, m):
				_swap(scene, mi, k, m as StandardMaterial3D)
				n += 1
	if n:
		mi.set_meta("world_water", true)
	return n


static func _is_water(mi: MeshInstance3D, m: Material) -> bool:
	if not (m is StandardMaterial3D):
		return false
	var s := m as StandardMaterial3D
	var name := m.resource_name
	var low := (name + " " + String(mi.name)).to_lower()
	for w in NOT:
		if low.contains(w):
			return false
	if s.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and s.albedo_color.a > 0.99:
		return false
	return name in NAMES or (name == "" and String(mi.name) in NODE_NAMES)


static func _swap(scene: Node, mi: MeshInstance3D, k: int, src: StandardMaterial3D) -> void:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.resource_name = (src.resource_name + " (garden water)") if src.resource_name != "" else "World Water"
	var place: Array = PLACES.get(scene.scene_file_path, DEFAULT_GLINT)
	m.set_shader_parameter("glint_colour", place[0])
	m.set_shader_parameter("glint", place[1])
	m.set_shader_parameter("motion", 0.0 if Settings.reduce_motion else 1.0)
	# A thinner, softer shore line than the garden's: many of these are shallow pools, which it would wash out white
	m.set_shader_parameter("edge_width", 0.06)
	m.set_shader_parameter("edge_strength", 0.3)
	colours(m, src)
	if k < 0:
		mi.material_override = m
	else:
		mi.set_surface_override_material(k, m)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Kept on the mesh, so the seasons (scripts/seasons.gd) can take their own copy of it later and still be followed
	mi.set_meta("water_source", src)
	var w := scene.get_node_or_null("World Water")
	if w == null:
		w = (load("res://scripts/world_water.gd") as GDScript).new()
		w.name = "World Water"
		scene.add_child(w)
	w.call("add", mi, m)


static func colours(m: ShaderMaterial, src: StandardMaterial3D) -> void:
	# The water's own colour, lighter in the shallows and deep and rich in the middle, with a pale shore line. Nearly
	# opaque pale water is ice (Willow Pond in winter): still, glassy and white.
	var c := src.albedo_color
	var base := Color(c.r, c.g, c.b)
	var frozen := c.a > 0.95 and base.v > 0.8
	m.set_shader_parameter("shallow", base.lerp(Color.WHITE, 0.12))
	m.set_shader_parameter("deep", Color(base.r * 0.55, base.g * 0.62, base.b * 0.7))
	m.set_shader_parameter("edge_colour", base.lerp(Color.WHITE, 0.75))
	m.set_shader_parameter("clear_depth", 0.05 if frozen else 0.9)
	m.set_shader_parameter("ripple", 0.08 if frozen else 1.0)
	m.set_shader_parameter("sheen", 0.85 if frozen else 0.6)
	m.set_meta("frozen", frozen)


func add(mi: MeshInstance3D, m: ShaderMaterial) -> void:
	_pairs.append([mi, m, Color(0, 0, 0, -1)])


func swapped() -> int:
	return _pairs.size()


func _process(delta: float) -> void:
	# Something recoloured a source (the seasons, the tide): follow it
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	# Water can be freed while the place is still loaded (a quarter or a stretch of land streaming out), so drop it
	# here. It has to be checked before it goes into a typed variable: assigning a freed node to one is a script error,
	# which stops the game dead when it runs from the editor.
	_pairs = _pairs.filter(func(p): return is_instance_valid(p[0]))
	for p in _pairs:
		var mi: MeshInstance3D = p[0]
		var src := (mi.get_meta("water_source") if mi.has_meta("water_source") else null) as StandardMaterial3D
		if src and src.albedo_color != p[2]:
			p[2] = src.albedo_color
			colours(p[1], src)
