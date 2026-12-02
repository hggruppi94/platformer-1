extends RefCounted

# The ground's real surfaces (1 Dec 2026, Hayden: "redo the map ... more realistic map surfaces", "I want this game to
# feel mystical"). scripts/world_detail.gd asks material_for() for each ground mesh it dresses; grassy ground (any
# vertex-coloured land, and any ground whose material is named for grass) gets scripts/ground_surface.gdshader with the
# baked ground patches (tools/build_prop_surfaces.py turf, moss_ground, cobble_path, sand, cliff_strata) instead of the
# plain noise of ground_detail.gdshader. Plazas, floors and other plain grounds keep the old shader.
#
# We read open-source terrain work first (Hayden's rule): TokisanGames/Terrain3D (MIT: texture layers in arrays, height
# blending by each texture's own height, and reading a texture twice turned to hide the repeat),
# acegiak/Godot4TerrainShader (Apache 2.0: triplanar cliffs) and Ben Golus's whiteout normal blending. Ideas only, the
# shader is our own; the ground meshes and the builders stay as they are, so nothing placed on them moves.
#
# Loaded with load() (no class_name), like the other dressing scripts.

const SHADER := preload("res://scripts/ground_surface.gdshader")
const KINDS := ["turf", "moss_ground", "cobble_path", "sand", "cliff_strata"]
const DIR := "res://models/props/surfaces/"
const SIZE := 1024

# Material names that mean grass (the whole mesh is one surface, layer 0 turf or 1 moss)
const GRASS_WORDS := ["grass", "lawn", "meadow", "field", "green", "turf"]
const MOSS_WORDS := ["moss", "forest floor", "woods"]

# Each place's colours that mean path and sand on its land (from the builders: build_town.gd THEMES, earth_land.gd)
const VOID_PATH := Color(0.74, 0.68, 0.9)
const VOID_SAND := Color(0.9, 0.55, 0.75)
const EARTH_SAND := Color(0.62, 0.55, 0.4)

# The glow in the cracks: teal everywhere, like the props' rune cracks (fainter on Earth)
const GLOW_VOID := Color(0.35, 1.0, 0.9)
const GLOW_EARTH := Color(0.45, 0.95, 0.85)
const GLOW_OTHER := Color(0.4, 0.95, 0.9)

static var _arrays := {}            # "albedo"/"normal"/"orm" -> Texture2DArray, made once
static var _cache := {}             # [source material, place kind, layer] -> ShaderMaterial
static var mystic := 1.0            # tests and pictures can turn the glow off
static var zoysia := 1.0            # the zoysia cushions, combing and wind on the turf (pictures turn it off for "before")


static func ready() -> bool:
	# True when the baked ground patches are all there and could be read into arrays (never headless: there are no
	# pictures to read there, so the old shader stays)
	if DisplayServer.get_name() == "headless":
		return false
	return _arrays_made()


static func layer_for(mi: MeshInstance3D, src: StandardMaterial3D) -> int:
	# -2: not grass (keep the old shader); -1: land with its own colours (the shader picks per spot); 0 / 1: all one
	if src.vertex_color_use_as_albedo:
		return -1
	var low := String(src.resource_name).to_lower() + " " + String(mi.name).to_lower()
	for w in MOSS_WORDS:
		if low.contains(w):
			return 1
	for w in GRASS_WORDS:
		if low.contains(w):
			return 0
	return -2


static func place_kind(scene: Node) -> String:
	var path := scene.scene_file_path
	if path.begins_with("res://scenes/town/"):
		return "void"
	if path.begins_with("res://scenes/earth/"):
		return "earth"
	return "other"


static func material_for(src: StandardMaterial3D, layer: int, place: String, alien: bool) -> ShaderMaterial:
	var key := [src, place, layer]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.resource_name = "Ground Surface"
	m.shader = SHADER
	m.set_shader_parameter("base", src.albedo_color)
	m.set_shader_parameter("use_vertex", src.vertex_color_use_as_albedo)
	m.set_shader_parameter("vertex_srgb", src.vertex_color_is_srgb)
	m.set_shader_parameter("metallic", src.metallic)
	m.set_shader_parameter("glints", 1.0 if alien else 0.0)
	m.set_shader_parameter("force_layer", maxi(layer, -1))
	m.set_shader_parameter("albedo_tex", _arrays["albedo"])
	m.set_shader_parameter("normal_tex", _arrays["normal"])
	m.set_shader_parameter("orm_tex", _arrays["orm"])
	m.set_shader_parameter("mystic", mystic)
	m.set_shader_parameter("zoysia", zoysia)
	# Reduce motion: the grass still breathes in the wind, just gently
	var settings := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")
	if settings and settings.reduce_motion:
		m.set_shader_parameter("wind", 0.3)
	match place:
		"void":
			m.set_shader_parameter("path_tint", _lin(VOID_PATH, src))
			m.set_shader_parameter("sand_tint", _lin(VOID_SAND, src))
			m.set_shader_parameter("glow_colour", GLOW_VOID)
		"earth":
			m.set_shader_parameter("sand_tint", _lin(EARTH_SAND, src))
			m.set_shader_parameter("glow_colour", GLOW_EARTH)
			m.set_shader_parameter("mystic", mystic * 0.6)
		_:
			m.set_shader_parameter("glow_colour", GLOW_OTHER)
	_cache[key] = m
	return m


static func _lin(c: Color, src: StandardMaterial3D) -> Vector3:
	# The shader compares against the vertex colour as it ends up in the shader (made linear where the output isn't
	# sRGB already), so the reference colour goes the same way; Forward+ draws in linear.
	var out := c
	if src.vertex_color_is_srgb and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		out = c.srgb_to_linear()
	return Vector3(out.r, out.g, out.b)


static func _arrays_made() -> bool:
	if not _arrays.is_empty():
		return true
	var sets := {"albedo": [], "normal": [], "orm": []}
	for kind in KINDS:
		var files := {"albedo": "%s%s_%s_color.png" % [DIR, kind, kind], "normal": "%s%s_%s_normal.png" % [DIR, kind, kind],
			"orm": "%s%s_%s_orm.png" % [DIR, kind, kind]}
		for k in files:
			if not ResourceLoader.exists(files[k]):
				return false
			var tex := load(files[k]) as Texture2D
			var img: Image = tex.get_image() if tex else null
			if img == null:
				return false
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			img.clear_mipmaps()
			if img.get_width() != SIZE or img.get_height() != SIZE:
				img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
			img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			sets[k].append(img)
	for k in sets:
		var arr := Texture2DArray.new()
		if arr.create_from_images(sets[k]) != OK:
			_arrays.clear()
			return false
		_arrays[k] = arr
	return true
