extends RefCounted

# Fluffy zoysia blades on the grass (2 Dec 2026, Hayden: "more like Korean zoysia grass ... the uniquely fluffy,
# cushiony, and lumpy texture"). scripts/world_detail.gd calls add() for each ground that got the real grass surface
# (scripts/ground_surfaces.gd): it puts a MultiMeshInstance3D on the ground holding the same mesh SHELLS times, and
# scripts/grass_shells.gdshader lifts each copy a little higher and keeps only the blades. Nothing new to collide with,
# no shadows, and only drawn near the camera, so it stays cheap. Off on the Simple lighting setting, which is for slower
# computers.
#
# Loaded with load() (no class_name), like the other dressing scripts.

const SHADER := preload("res://scripts/grass_shells.gdshader")
const SHELLS := 10
const NAME := "GrassShells"

static var _cache := {}             # ground ShaderMaterial -> shell ShaderMaterial


static func wanted() -> bool:
	var settings := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")
	return settings == null or String(settings.lighting) != "simple"


static func add(mi: MeshInstance3D, ground: ShaderMaterial) -> MultiMeshInstance3D:
	if mi.get_node_or_null(NAME):
		return mi.get_node(NAME)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mi.mesh
	mm.instance_count = SHELLS
	for i in SHELLS:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var shells := MultiMeshInstance3D.new()
	shells.name = NAME
	shells.multimesh = mm
	shells.material_override = material_for(ground)
	shells.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The layers float a few centimetres up, so the box needs a little head room to not be culled too soon
	shells.extra_cull_margin = 0.2
	mi.add_child(shells)
	return shells


static func material_for(ground: ShaderMaterial) -> ShaderMaterial:
	if _cache.has(ground):
		return _cache[ground]
	var m := ShaderMaterial.new()
	m.resource_name = "Grass Shells"
	m.shader = SHADER
	for k in ["base", "use_vertex", "vertex_srgb", "albedo_tex", "force_layer", "path_tint", "sand_tint", "wind"]:
		var v: Variant = ground.get_shader_parameter(k)
		if v != null:
			m.set_shader_parameter(k, v)
	m.set_shader_parameter("shells", float(SHELLS))
	_cache[ground] = m
	return m
