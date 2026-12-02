extends RefCounted

# The storybook touches on each quarter's land (2 Dec 2026, Hayden: "whimsical fantasy-style game detail", and
# "Google fantasy landscapes or get inspo from github"). What the fantasy landscape art we looked at shares: little
# islands floating overhead with grassy tops, hanging rock and a fall of light pouring off them; giant toadstools;
# glowing flowers in drifts; bright, soft colours. scripts/quarter_land.gd calls dress() once its land is built.
#
# Nothing here is solid and nothing sits on the flat places, paths or water (quarter_land.gd keep_flat()), so no walk
# or placement changes. Plain shapes and shared materials, so static_batch.gd merges it all into a few draws.

const LAND := "res://scripts/quarter_land.gd"

# Per quarter: the floating islands' grass and rock, their light falls, the toadstools' caps, spots and glow, and the
# flowers' colours
const LOOKS := {
	"midnight": {"top": Color(0.55, 0.7, 0.95), "under": Color(0.3, 0.32, 0.55), "fall": Color(0.55, 0.85, 1.0),
		"cap": Color(0.35, 0.45, 0.95), "spots": Color(0.85, 0.95, 1.0), "gill": Color(0.4, 0.95, 1.0),
		"flowers": [Color(0.6, 0.9, 1.0), Color(0.8, 0.75, 1.0), Color(0.95, 0.95, 1.0)], "seed": 31},
	"dawn": {"top": Color(0.5, 0.8, 0.42), "under": Color(0.62, 0.48, 0.42), "fall": Color(0.75, 0.95, 1.0),
		"cap": Color(0.98, 0.5, 0.62), "spots": Color(1.0, 0.95, 0.85), "gill": Color(1.0, 0.75, 0.6),
		"flowers": [Color(1.0, 0.6, 0.75), Color(1.0, 0.9, 0.5), Color(0.95, 0.95, 1.0)], "seed": 42},
	"noon": {"top": Color(0.62, 0.78, 0.38), "under": Color(0.82, 0.5, 0.32), "fall": Color(1.0, 0.9, 0.55),
		"cap": Color(1.0, 0.72, 0.2), "spots": Color(1.0, 0.98, 0.85), "gill": Color(1.0, 0.85, 0.4),
		"flowers": [Color(1.0, 0.4, 0.75), Color(1.0, 0.65, 0.3), Color(0.55, 0.95, 0.9)], "seed": 53},
	"dusk": {"top": Color(0.82, 0.48, 0.22), "under": Color(0.4, 0.3, 0.3), "fall": Color(1.0, 0.75, 0.4),
		"cap": Color(0.85, 0.25, 0.3), "spots": Color(1.0, 0.92, 0.75), "gill": Color(1.0, 0.65, 0.25),
		"flowers": [Color(1.0, 0.7, 0.3), Color(0.95, 0.5, 0.8), Color(0.6, 1.0, 0.8)], "seed": 64},
}

const ISLANDS := 6
const OVERHEAD := 4                    # more islands high up over the middle (Hayden: "should they be up above as well?")
const TOADSTOOLS := 16
const FLOWERS := 520

static var _mats := {}


static func dress(root: Node3D, id: String) -> void:
	if not LOOKS.has(id):
		return
	var look: Dictionary = LOOKS[id]
	var holder := Node3D.new()
	holder.name = "Storybook"
	root.add_child(holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(look.seed) * 7919
	_islands(holder, id, look, rng)
	_toadstools(holder, id, look, rng)
	_flowers(holder, id, look, rng)


static func _land() -> Script:
	return load(LAND)


static func _solid(key: String, c: Color, rough := 0.85) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = c
	m.roughness = rough
	_mats[key] = m
	return m


static func _glow(key: String, c: Color, energy := 1.4, alpha := 1.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
	_mats[key] = m
	return m


static func _lightfall(c: Color) -> ShaderMaterial:
	# A thin falling veil of light that shimmers and fades away as it drops (UV.y runs down the cylinder's side), so
	# it reads as a trickle of magic, not a solid post holding the island up.
	var key := "lightfall %s" % c.to_html()
	if _mats.has(key):
		return _mats[key]
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color;
void fragment() {
	float fade = pow(1.0 - UV.y, 1.8);
	float streaks = 0.55 + 0.45 * sin(UV.x * 40.0 + TIME * 0.7) * sin(UV.y * 18.0 - TIME * 2.5);
	ALBEDO = tint.rgb;
	ALPHA = clamp(fade * streaks * 0.55, 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.resource_name = "Floating Isle Lightfall"
	m.shader = sh
	m.set_shader_parameter("tint", c)
	_mats[key] = m
	return m


static func _mesh(parent: Node3D, name: String, mesh: Mesh, m: Material, at: Vector3, rot := Vector3.ZERO,
		scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	mi.scale = scale
	parent.add_child(mi)
	return mi


static func _lumpy(prim: PrimitiveMesh, seed: int, bump: float, twist: float, size: float) -> ArrayMesh:
	# A plain shape made into rock: every point pushed in or out by noise (so no two islands match) and, going down,
	# screwed round by `twist` radians, so the underside hangs like a wrung-out cloth
	var arrays := prim.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = 0.9 / maxf(size, 0.5)
	n.fractal_octaves = 3
	var top := -INF
	var bottom := INF
	for v in verts:
		top = maxf(top, v.y)
		bottom = minf(bottom, v.y)
	var span := maxf(top - bottom, 0.01)
	for i in verts.size():
		var v := verts[i]
		var out := Vector3(v.x, 0.0, v.z)
		var k := n.get_noise_3dv(v) * bump
		if out.length() > 0.01:
			v += out.normalized() * k
		v.y += n.get_noise_3d(v.x + 40.0, v.y, v.z) * bump * 0.5
		var turn := twist * (top - v.y) / span
		verts[i] = Vector3(v.x * cos(turn) - v.z * sin(turn), v.y, v.x * sin(turn) + v.z * cos(turn))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for j in idx:
		st.add_vertex(verts[j])
	st.generate_normals()
	return st.commit()


static func _open_spot(id: String, rng: RandomNumberGenerator, r_min: float, r_max: float) -> Vector3:
	# Somewhere off the flat places, paths and water, not too steep; Vector3.INF if no luck
	var land := _land()
	for _try in 40:
		var a := rng.randf() * TAU
		var r := rng.randf_range(r_min, r_max)
		var x := cos(a) * r
		var z := sin(a) * r
		if land.keep_flat(id, x, z) < 0.85:
			continue
		var h: float = land.at(id, x, z)
		if h < land.water_level(id) + 0.4 or h < -0.2:
			continue
		var slope := absf(land.at(id, x + 1.5, z) - land.at(id, x - 1.5, z)) \
			+ absf(land.at(id, x, z + 1.5) - land.at(id, x, z - 1.5))
		if slope > 2.4:
			continue
		return Vector3(x, h, z)
	return Vector3.INF


static func _islands(holder: Node3D, id: String, look: Dictionary, rng: RandomNumberGenerator) -> void:
	# Little islands drifting over the quarter's edge: a grassy dome, hanging rock under it, rocks dangling, a fall of
	# light pouring off one side, and a toadstool or two on top
	var land := _land()
	var grass := _solid("Floating Isle Grass " + id, look.top, 0.9)
	var rock := _solid("Floating Isle Rock " + id, look.under, 0.95)
	var fall := _lightfall(look.fall)
	var group := Node3D.new()
	group.name = "Floating Isles"
	holder.add_child(group)
	var kinds: Array = ["dome", "spire", "slab", "twin", "tilted", "cluster"]
	for i in range(kinds.size() - 1, 0, -1):              # shuffled with the quarter's own dice, so each differs
		var j := rng.randi_range(0, i)
		var t: String = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	for k in ISLANDS + OVERHEAD:
		var high := k >= ISLANDS
		var a := k * TAU / (OVERHEAD if high else ISLANDS) + rng.randf_range(-0.25, 0.25)
		if absf(wrapf(a - PI * 0.5, -PI, PI)) < 0.45:
			a += 0.6                                    # keep clear of the sky over the way in (+Z)
		var r := rng.randf_range(12.0, 50.0) if high else rng.randf_range(62.0, 90.0)
		var x := cos(a) * r
		var z := sin(a) * r
		var ground: float = land.at(id, x, z)
		# Every island its own shape: a few are huge, some are pebbles, and each is a lumpy rock twisted, squashed
		# and stretched its own way (Hayden: "make a rudimentary shape and twist and turn it + resize")
		var size: float = rng.randf_range(4.5, 8.5) * [0.45, 0.7, 1.0, 1.0, 1.4, 2.0][rng.randi() % 6]
		# Overhead ones are huge, and one round the edge is a giant: size is only scale, so it costs no extra frames
		# (Hayden: "Dont be afraid to make them huge as long as they dont reduce framerate")
		if high:
			size = minf(size * rng.randf_range(1.8, 3.0), 22.0)
		elif k == 0:
			size = clampf(size, 7.0, 8.0) * 2.6
		var g := Node3D.new()
		g.name = "Floating Isle %d" % (k + 1)
		g.position = Vector3(x, maxf(ground, 0.0) + (rng.randf_range(70.0, 110.0) if high else rng.randf_range(20.0, 32.0)) + size * 0.6, z)
		g.rotation.y = rng.randf() * TAU
		group.add_child(g)
		# Each island in a quarter gets a different kind of silhouette, so no two read alike from the ground
		var kind: String = kinds[k % kinds.size()]
		var shape := Vector3(rng.randf_range(0.7, 1.5), rng.randf_range(0.7, 1.6), rng.randf_range(0.7, 1.5))
		var tilt := 0.18
		match kind:
			"spire": shape = Vector3(rng.randf_range(0.6, 0.8), rng.randf_range(1.2, 1.6), rng.randf_range(0.6, 0.8))
			"slab": shape = Vector3(rng.randf_range(1.4, 1.9), rng.randf_range(0.5, 0.7), rng.randf_range(1.2, 1.7))
			"tilted": tilt = 0.5
		var body := Node3D.new()
		body.name = "Isle Body"
		body.scale = shape
		body.rotation = Vector3(rng.randf_range(-tilt, tilt), rng.randf() * TAU, rng.randf_range(-tilt, tilt))
		g.add_child(body)
		body.set_meta("kind", kind)
		var top_h := 0.0
		match kind:
			"twin":
				top_h = _isle_lump(body, rock, grass, kind, size * 0.8, Vector3(-size * 0.55, 0, 0), rng)
				_isle_lump(body, rock, grass, kind, size * 0.55, Vector3(size * 0.75, -size * 0.35, size * 0.2), rng)
			"cluster":
				top_h = _isle_lump(body, rock, grass, kind, size * 0.65, Vector3.ZERO, rng)
				for c in 3:
					var ca := c * TAU / 3.0 + rng.randf_range(-0.4, 0.4)
					_isle_lump(body, rock, grass, kind, size * rng.randf_range(0.25, 0.4),
						Vector3(cos(ca) * size * 1.1, -size * rng.randf_range(0.2, 0.9), sin(ca) * size * 1.1), rng)
			_:
				top_h = _isle_lump(body, rock, grass, kind, size, Vector3.ZERO, rng)
		var top_y := top_h * shape.y * 0.42
		# Lift it so its hanging rock never reaches down into the ground (a giant spire hangs a long way)
		var hang_down := size * shape.y * (4.7 if kind == "spire" else 2.5) * (1.5 if kind == "cluster" else 1.0)
		g.position.y = maxf(g.position.y, maxf(ground, 0.0) + hang_down + 10.0)
		# The fall of light off its edge, fading as it drops
		var curtain := CylinderMesh.new()
		curtain.top_radius = size * 0.12
		curtain.bottom_radius = size * 0.22
		curtain.height = (g.position.y - ground) * 0.7          # it fades out before it reaches the ground
		curtain.radial_segments = 8
		curtain.cap_top = false
		curtain.cap_bottom = false
		if not high:                                        # one overhead would pour a pillar through the base
			_mesh(g, "Isle Lightfall", curtain, fall, Vector3(size * 0.9 * shape.x, -curtain.height * 0.5, 0))
		# A toadstool or two growing on top
		for t in rng.randi_range(1, 2):
			var ta := rng.randf() * TAU
			var tr := size * rng.randf_range(0.0, 0.4)
			_toadstool(g, look, id, Vector3(cos(ta) * tr * shape.x, top_y, sin(ta) * tr * shape.z),
				rng.randf_range(1.6, 2.6) * clampf(size / 6.5, 0.6, 1.6), rng)


static func _isle_lump(body: Node3D, rock: Material, grass: Material, kind: String, size: float, at: Vector3,
		rng: RandomNumberGenerator) -> float:
	# One lump of floating island: a lumpy grass cap over rock that tapers and twists as it hangs, with stones
	# dangling under it. The kind changes the proportions: a spire hangs long and thin, a slab is flat and blunt.
	# Returns the cap's height so toadstools can sit on it.
	var seed := rng.randi()
	var twist := rng.randf_range(-1.4, 1.4)
	var cap_h := rng.randf_range(0.5, 0.9)
	var hang_h := rng.randf_range(1.0, 2.2)
	var tip := rng.randf_range(0.05, 0.35)
	var bump := 0.22
	match kind:
		"spire":
			cap_h = rng.randf_range(0.3, 0.45)
			hang_h = rng.randf_range(3.0, 4.5)
			tip = 0.02
			bump = 0.3
			twist = rng.randf_range(-2.6, 2.6)
		"slab":
			cap_h = rng.randf_range(0.2, 0.3)
			hang_h = rng.randf_range(0.5, 0.8)
			tip = rng.randf_range(0.55, 0.8)
			bump = 0.15
			twist = rng.randf_range(-0.4, 0.4)
	var dome := SphereMesh.new()
	dome.radius = size
	dome.height = size * cap_h
	dome.is_hemisphere = true
	dome.radial_segments = int(clampf(size * 3.0, 24.0, 48.0))   # big ones get more sides, so they stay round
	dome.rings = int(clampf(size * 0.8, 8.0, 16.0))
	_mesh(body, "Isle Top", _lumpy(dome, seed, size * 0.12, 0.0, size), grass, at)
	var under := CylinderMesh.new()
	under.top_radius = size * 0.98
	under.bottom_radius = size * tip
	under.height = size * hang_h
	under.radial_segments = int(clampf(size * 2.0, 16.0, 40.0))
	under.rings = int(clampf(size * 1.2, 10.0, 24.0))
	_mesh(body, "Isle Underside", _lumpy(under, seed, size * bump, twist, size), rock,
		at + Vector3(0, -under.height * 0.5, 0))
	for d in rng.randi_range(0 if kind == "slab" else 1, 4):
		var hang := CylinderMesh.new()
		var hr := size * rng.randf_range(0.1, 0.28)
		hang.top_radius = hr
		hang.bottom_radius = hr * 0.15
		hang.height = hr * rng.randf_range(2.5, 5.0)
		hang.radial_segments = 7
		hang.rings = 3
		var da := rng.randf() * TAU
		var dr := size * rng.randf_range(0.3, 0.75)
		_mesh(body, "Hanging Rock", _lumpy(hang, seed + 2 + d, hr * 0.25, twist, hr), rock,
			at + Vector3(cos(da) * dr, -under.height * rng.randf_range(0.3, 0.6) - hr, sin(da) * dr),
			Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
	return dome.height


static func _toadstool(parent: Node3D, look: Dictionary, id: String, at: Vector3, tall: float,
		rng: RandomNumberGenerator) -> void:
	var g := Node3D.new()
	g.name = "Toadstool"
	g.position = at
	g.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12))
	parent.add_child(g)
	var stem := CylinderMesh.new()
	stem.top_radius = tall * 0.12
	stem.bottom_radius = tall * 0.2
	stem.height = tall
	stem.radial_segments = 10
	_mesh(g, "Toadstool Stem", stem, _solid("Toadstool Stem", Color(0.96, 0.92, 0.84), 0.8), Vector3(0, tall * 0.5, 0))
	var cap := SphereMesh.new()
	cap.radius = tall * 0.62
	cap.height = tall * 0.55
	cap.is_hemisphere = true
	cap.radial_segments = 18
	cap.rings = 6
	_mesh(g, "Toadstool Cap", cap, _solid("Toadstool Cap " + id, look.cap, 0.55), Vector3(0, tall * 0.93, 0))
	var gill := CylinderMesh.new()
	gill.top_radius = tall * 0.6
	gill.bottom_radius = tall * 0.6
	gill.height = 0.04
	gill.radial_segments = 18
	_mesh(g, "Toadstool Glow", gill, _glow("Toadstool Glow " + id, look.gill, 1.2), Vector3(0, tall * 0.92, 0))
	var spot := SphereMesh.new()
	spot.radius = tall * 0.08
	spot.height = tall * 0.08
	spot.radial_segments = 8
	spot.rings = 4
	var spots := _solid("Toadstool Spots " + id, look.spots, 0.6)
	for s in 6:
		var sa := s * TAU / 6.0 + rng.randf_range(-0.3, 0.3)
		var up := rng.randf_range(0.35, 0.95)                   # 0 the rim, 1 the top
		var cr := tall * 0.62 * sqrt(1.0 - up * up)
		var ch := tall * 0.93 + tall * 0.55 * up
		_mesh(g, "Toadstool Spot", spot, spots, Vector3(cos(sa) * cr, ch, sin(sa) * cr))


static func _toadstools(holder: Node3D, id: String, look: Dictionary, rng: RandomNumberGenerator) -> void:
	# Giant toadstools in little rings on the slopes, glowing softly underneath
	var group := Node3D.new()
	group.name = "Giant Toadstools"
	holder.add_child(group)
	var made := 0
	for _cluster in TOADSTOOLS / 3 + 2:
		if made >= TOADSTOOLS:
			break
		var c := _open_spot(id, rng, 30.0, 92.0)
		if c == Vector3.INF:
			continue
		for k in rng.randi_range(2, 4):
			var off := Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(-3.5, 3.5))
			var p := c + off
			var land := _land()
			if land.keep_flat(id, p.x, p.z) < 0.85:
				continue
			p.y = land.at(id, p.x, p.z) - 0.1
			var tall := rng.randf_range(2.2, 5.5) if k == 0 else rng.randf_range(0.9, 2.4)
			_toadstool(group, look, id, p, tall, rng)
			made += 1


static func _flowers(holder: Node3D, id: String, look: Dictionary, rng: RandomNumberGenerator) -> void:
	# Drifts of glowing flowers: a few bright blooms close together, here and there over the open land
	var land := _land()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bloom := SphereMesh.new()
	bloom.radius = 0.13
	bloom.height = 0.2
	bloom.radial_segments = 6
	bloom.rings = 3
	mm.mesh = bloom
	var xs: Array[Transform3D] = []
	var cs: Array[Color] = []
	var cols: Array = look.flowers
	while xs.size() < FLOWERS:
		var c := _open_spot(id, rng, 22.0, 96.0)
		if c == Vector3.INF:
			break
		var col: Color = cols[rng.randi() % cols.size()]
		for k in rng.randi_range(10, 22):
			var p := c + Vector3(rng.randf_range(-2.8, 2.8), 0, rng.randf_range(-2.8, 2.8))
			if land.keep_flat(id, p.x, p.z) < 0.7:
				continue
			p.y = land.at(id, p.x, p.z) + rng.randf_range(0.12, 0.45)
			xs.append(Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), p))
			cs.append(col.lightened(rng.randf_range(0.0, 0.2)))
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
		mm.set_instance_color(i, cs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Glow Flowers"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.resource_name = "Glow Flowers"
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color(0.5, 0.5, 0.5)
	m.emission_energy_multiplier = 0.9
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmi.material_override = m
	mmi.set_meta("transforms", xs)
	holder.add_child(mmi)
