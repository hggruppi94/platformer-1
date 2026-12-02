extends RefCounted

# The land of a clock quarter (2 Dec 2026, Hayden: "do more with the actual terrain to make it feel like a genuine
# world with unique terrains"). Until now every quarter stood on a flat round disc. Each quarter that has a shape in
# SHAPES gets real land instead, made here at load (no big ground file in the repo, like scripts/earth_land.gd): its
# own landform rising from the flat places in the middle (the base, the path, the pass) out to the unseen wall.
#
# We read open-source terrain work first (Hayden's rule): ozikazina/Hydra (MIT: hydraulic erosion in Blender) and
# Guy-Shalev/terrain-generator (MIT: erosion, rivers and biomes on a height grid). Real droplet erosion is too slow to
# run as a quarter streams in, so the look of it comes from "eroded" noise instead: each layer of noise is damped where
# the layers under it are already steep, so slopes come out smooth with sharp ridges and gullies between them, the way
# rain carves real hills (Inigo Quilez's trick). Ideas only; the code is our own.
#
# One height for every spot (height()), used by the land's mesh and collision and by quarter_level.gd prop(), so
# everything put on the land stands on it. The places a quarter builds on stay flat (keep_flat()), so nothing placed
# before moves. Loaded with load()/preload (no class_name), like the other quarter scripts.

const TARN_ICE := preload("res://scripts/tarn_ice.gdshader")
const GARDEN_WATER := preload("res://scripts/garden_water.gdshader")
const SWAMP_WATER := preload("res://scripts/swamp_water.gdshader")
const LAND_WATER := preload("res://scripts/land_water.gd")
const WHIMSY := preload("res://scripts/land_whimsy.gd")
const STEP := 2.0                     # metres between the grid's points
const REACH := 106.0                  # the land runs out to here, just past the wall (quarter_level.gd WALL_R)

# Each landform: its form (how the height is made), how the edge rises (ridge height, where it starts), the inner roll,
# the colours by height, the places it keeps flat (x, z, radius: that much flat, then 10 m to blend), and its water
const SHAPES := {
	"midnight": {
		# The Moonwatch's frosty highlands: jagged ridges of slate rising to the wall, snow on their tops, crystal
		# scree on the steep sides, and a frozen moonlit tarn between the base and the Stargazers' Ring
		"form": "highlands", "ridge": 24.0, "ridge_from": 50.0, "roll": 1.6, "seed": 3101,
		"low": Color(0.2, 0.26, 0.42), "rock": Color(0.3, 0.33, 0.48), "snow": Color(0.78, 0.82, 0.95),
		"snow_from": 9.0,
		"flat": [Vector3(0, -12, 20), Vector3(48, -26, 20), Vector3(-40, -20, 20), Vector3(-38, 30, 20), Vector3(5.5, 58, 20)],
		"tarn": Vector4(30.0, 36.0, 13.0, 2.4),   # x, z, radius, depth
	},
	"dawn": {
		# The Daybreakers' terraced meadows: green steps of hillside climbing to the wall like old farm terraces, warm
		# earth on their risers, blossom and heather on the high ones, and a river winding behind the Sunrise Hall
		"form": "terraces", "ridge": 15.0, "ridge_from": 34.0, "roll": 1.2, "seed": 4207, "step": 2.1,
		"low": Color(0.42, 0.55, 0.3), "rock": Color(0.62, 0.5, 0.4), "snow": Color(0.86, 0.64, 0.66),
		"snow_from": 8.0, "wet": Color(0.36, 0.4, 0.32),
		"flat": [Vector3(0, -12, 26), Vector3(44, -18, 22), Vector3(-42, -14, 20), Vector3(0, 10, 18), Vector3(5.5, 58, 12)],
		"river": {"z": -60.0, "half": 7.0, "bed": -1.8, "level": -0.75},
	},
	"noon": {
		# The Highsun Crew's red-rock country: flat-topped mesas standing out of rippled dunes, layered sandstone
		# cliffs round the edge like a canyon's rim, and three stone arches the wind has worn through
		"form": "mesas", "ridge": 20.0, "ridge_from": 60.0, "roll": 1.1, "seed": 5303,
		"low": Color(0.82, 0.56, 0.3), "rock": Color(0.7, 0.3, 0.18), "snow": Color(0.9, 0.5, 0.26),
		"snow_from": 11.0, "bands": 0.18,
		"flat": [Vector3(0, -18, 36), Vector3(-9, 36, 9), Vector3(0, 38, 22), Vector3(5.5, 58, 12)],
		"arches": [Vector3(-64, 18, 0.6), Vector3(58, -58, 1.2), Vector3(-30, -80, -0.3)],
	},
	"dusk": {
		# The Lanternlight's autumn woods: soft rolling hills under the lantern trees, deep leaf litter going orange
		# on the tops, and a misty bog in the hollows where lights glow under the water
		"form": "woods", "ridge": 12.0, "ridge_from": 46.0, "roll": 2.2, "seed": 6421,
		"low": Color(0.3, 0.36, 0.18), "rock": Color(0.4, 0.28, 0.26), "snow": Color(0.78, 0.38, 0.14),
		"snow_from": 4.0, "wet": Color(0.22, 0.24, 0.18),
		"flat": [Vector3(0, -8, 36), Vector3(5.5, 58, 12)],
		"bog": {"bed": -1.1, "level": -0.4},
	},
}

static var _grids := {}               # id -> PackedFloat32Array, made once per game (a second visit is free)
static var _noise: FastNoiseLite
static var whimsy := true             # the storybook touches (scripts/land_whimsy.gd); off for before/after
static var enabled := true            # tests and before/after pictures can put the old flat ground back


static func has_land(id: String) -> bool:
	return enabled and SHAPES.has(id)


static func _n() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_noise.frequency = 1.0
	return _noise


static func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x) if a < b else 1.0 - smoothstep(b, a, x)


static func eroded(x: float, z: float, freq: float, octaves: int, seed_shift: float) -> float:
	# Noise in 0..1 whose finer layers fade out where the coarser ones are steep (smooth slopes, sharp creases)
	var n := _n()
	var p := Vector2(x, z) * freq + Vector2(seed_shift, -seed_shift * 0.7)
	var sum := 0.0
	var amp := 0.5
	var d := Vector2.ZERO
	var e := 0.01
	for k in octaves:
		var v := n.get_noise_2d(p.x, p.y)
		var g := Vector2(n.get_noise_2d(p.x + e, p.y) - v, n.get_noise_2d(p.x, p.y + e) - v) / e
		d += g
		sum += amp * v / (1.0 + d.dot(d) * 0.6)
		amp *= 0.5
		p = Vector2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6)   # twice as fine, turned, so layers don't line up
	return clampf(sum + 0.5, 0.0, 1.0)


static func ridged(x: float, z: float, freq: float, seed_shift: float) -> float:
	# Sharp crests: the noise folded over at its middle, warped a little so the ridges wander
	var n := _n()
	var wx := n.get_noise_2d(x * freq * 0.5 + 40.0 + seed_shift, z * freq * 0.5) * 18.0
	var wz := n.get_noise_2d(x * freq * 0.5 - 40.0, z * freq * 0.5 + seed_shift) * 18.0
	var r := 1.0 - absf(n.get_noise_2d((x + wx) * freq + seed_shift, (z + wz) * freq))
	return r * r


static func keep_flat(id: String, x: float, z: float) -> float:
	# 0 where a quarter builds (so it stays where quarter_level.gd puts it), 1 out in the open: the path in, the
	# quarter's own places (SHAPES "flat") and the pass's mouth on the town side
	var k := 1.0
	k *= _ss(9.0, 16.0, absf(x)) if z > -32.0 else 1.0
	for c in SHAPES[id].get("flat", []):
		var f: Vector3 = c
		k *= _ss(f.z, f.z + 10.0, Vector2(x - f.x, z - f.y).length())
	k *= _ss(18.0, 30.0, absf(x)) if z > 60.0 else 1.0
	return k


static func _terrace(h: float, step: float) -> float:
	# Flat treads and short steep risers, like hillside fields
	var t := h / step
	return (floor(t) + _ss(0.68, 1.0, t - floor(t))) * step


static func river_z(x: float, z0: float) -> float:
	return z0 + sin(x * 0.045) * 10.0 + sin(x * 0.11 + 1.3) * 4.0


static func height(id: String, x: float, z: float) -> float:
	if not has_land(id):
		return 0.0
	var s: Dictionary = SHAPES[id]
	var sh := float(s.seed) * 0.013
	var r := Vector2(x, z).length()
	# The town's side (+Z, where the pass joins the Void) stays low so the ground meets the Void's
	var void_side := _ss(0.25, 0.6, z / maxf(r, 0.01)) if r > 30.0 else 0.0
	var edge := _ss(float(s.ridge_from), 98.0, r) * (1.0 - void_side * 0.85)
	var ridge := float(s.ridge)
	var roll := float(s.roll)
	var h := 0.0
	match str(s.get("form", "highlands")):
		"terraces":
			# Hills that rise to the wall, plus little ones further in, cut into steps
			var hill := edge * ridge * pow(eroded(x, z, 0.013, 5, sh), 1.1) * 1.3
			hill += maxf(eroded(x, z, 0.028, 4, sh + 5.0) - 0.45, 0.0) * 14.0 * _ss(18.0, 40.0, r) * (1.0 - void_side * 0.7)
			h = _terrace(hill, float(s.step))
			h += (eroded(x, z, 0.06, 3, sh + 9.0) - 0.5) * roll
		"mesas":
			# Rippled dunes, flat-topped mesas standing out of them, and a layered canyon rim at the edge
			var warp := _n().get_noise_2d(x * 0.02 + sh, z * 0.02) * 3.0
			var dune := pow(0.5 + 0.5 * sin((x * 0.6 + z * 0.8) * 0.16 + warp), 3.0) * roll * 1.6
			dune += (eroded(x, z, 0.035, 3, sh + 9.0) - 0.5) * roll
			var mask := _ss(0.56, 0.6, eroded(x, z, 0.02, 3, sh)) * _ss(28.0, 44.0, r) * (1.0 - void_side)
			var top := ridge * (0.5 + 0.25 * eroded(x, z, 0.008, 2, sh + 3.0))
			var rim := _terrace(edge * ridge * pow(ridged(x, z, 0.016, sh) * 0.6 + eroded(x, z, 0.012, 4, sh) * 0.6, 1.2), 3.2)
			h = maxf(maxf(dune, mask * top), rim)
		"woods":
			# Soft wooded hills, higher towards the wall
			h = edge * ridge * pow(eroded(x, z, 0.014, 5, sh), 1.3) * 1.4
			h += (eroded(x, z, 0.03, 4, sh + 9.0) - 0.45) * roll * 2.0 * _ss(14.0, 34.0, r)
		_:
			var crest := ridged(x, z, 0.018, sh) * 0.65 + eroded(x, z, 0.012, 5, sh) * 0.55
			h = edge * ridge * pow(crest, 1.4)
			h += (eroded(x, z, 0.03, 4, sh + 9.0) - 0.5) * roll * 2.0
	var flat := keep_flat(id, x, z)
	h *= flat
	if s.has("tarn"):
		var t: Vector4 = s.tarn
		var dt := Vector2(x - t.x, z - t.y).length()
		h = lerpf(h, -t.w, _ss(t.z + 6.0, t.z * 0.6, dt))
	if s.has("river"):
		# A river winding across behind the base, through a gorge where it meets the hills
		var rv: Dictionary = s.river
		var d := absf(z - river_z(x, float(rv.z)))
		h = lerpf(h, float(rv.bed), _ss(float(rv.half) + 5.0, float(rv.half) * 0.45, d))
	if s.has("bog"):
		# Hollows out in the woods fill with bog water
		var bg: Dictionary = s.bog
		var n := eroded(x, z, 0.03, 3, sh + 20.0)
		var where := _ss(28.0, 38.0, r) * _ss(92.0, 80.0, r) * flat
		h = lerpf(h, float(bg.bed), _ss(0.4, 0.3, n) * where)
	return h


static func water_level(id: String) -> float:
	# The height of the quarter's open water (its river or bog), or nothing (-INF)
	var s: Dictionary = SHAPES.get(id, {})
	if s.has("river"):
		return float(s.river.level)
	if s.has("bog"):
		return float(s.bog.level)
	return -INF


static func grid(id: String) -> PackedFloat32Array:
	# Every height on the land's grid, worked out once a game
	if _grids.has(id):
		return _grids[id]
	var n := int(REACH * 2.0 / STEP) + 1
	var g := PackedFloat32Array()
	g.resize(n * n)
	for j in n:
		for i in n:
			g[j * n + i] = height(id, -REACH + i * STEP, -REACH + j * STEP)
	_grids[id] = g
	return g


static func at(id: String, x: float, z: float) -> float:
	# The height of the land's drawn surface at a spot (the grid's cells, close to the collision)
	if not has_land(id):
		return 0.0
	var g := grid(id)
	var n := int(REACH * 2.0 / STEP) + 1
	var fx := clampf((x + REACH) / STEP, 0.0, n - 1.001)
	var fz := clampf((z + REACH) / STEP, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	var a := g[j * n + i]
	var b := g[j * n + i + 1]
	var c := g[(j + 1) * n + i]
	var d := g[(j + 1) * n + i + 1]
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


static func colour(id: String, h: float, slope: float) -> Color:
	var s: Dictionary = SHAPES[id]
	var c: Color = s.low
	var rock: Color = s.rock
	if s.has("bands"):
		# Layered sandstone: paler and darker bands up the cliffs
		rock = rock.lerp(Color(0.95, 0.8, 0.62), float(s.bands) * (0.5 + 0.5 * sin(h * 2.1))) \
			.darkened(float(s.bands) * 0.6 * (0.5 + 0.5 * sin(h * 0.9 + 1.0)))
	c = c.lerp(rock, _ss(0.45, 0.8, slope))
	c = c.lerp(s.snow, _ss(float(s.snow_from), float(s.snow_from) + 4.0, h) * (1.0 - _ss(0.7, 0.95, slope) * 0.6))
	if s.has("wet"):
		c = c.lerp(s.wet, _ss(-0.1, -0.5, h))
	return c


static func build(parent: Node3D, id: String, grass: Color) -> Node3D:
	# The land's mesh (vertex coloured, so scripts/ground_surfaces.gd gives it the real surfaces) and its collision
	var s: Dictionary = SHAPES[id]
	var g := grid(id)
	var n := int(REACH * 2.0 / STEP) + 1
	var root := Node3D.new()
	root.name = "Quarter Land"
	parent.add_child(root)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	var low: Color = s.low.lerp(grass, 0.5)
	for j in n:
		for i in n:
			var h := g[j * n + i]
			var hl := g[j * n + maxi(i - 1, 0)]
			var hr := g[j * n + mini(i + 1, n - 1)]
			var hd := g[maxi(j - 1, 0) * n + i]
			var hu := g[mini(j + 1, n - 1) * n + i]
			var nrm := Vector3(hl - hr, STEP * 2.0, hd - hu).normalized()
			verts[j * n + i] = Vector3(-REACH + i * STEP, h, -REACH + j * STEP)
			norms[j * n + i] = nrm
			var slope := 1.0 - nrm.y
			var c := colour(id, h, slope * 3.0)
			if h < 0.2 and h > -0.1 and slope < 0.1:
				c = low
			cols[j * n + i] = c
	for j in n - 1:
		for i in n - 1:
			# Leave out the grid's corners well past the wall (nobody sees them, and they'd poke into the next quarter)
			var mid := Vector2(-REACH + (i + 0.5) * STEP, -REACH + (j + 0.5) * STEP)
			if mid.length() > REACH:
				continue
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Quarter Land Mesh"
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.resource_name = "Quarter Land"
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	mi.material_override = m
	root.add_child(mi)
	# Collision: the same grid as a height map (Godot's is centred and one unit a cell, so it's scaled up)
	var body := StaticBody3D.new()
	body.name = "Quarter Land Body"
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = g
	cs.shape = hm
	cs.scale = Vector3(STEP, 1.0, STEP)
	body.add_child(cs)
	root.add_child(body)
	if s.has("tarn"):
		_tarn(root, s.tarn)
	if water_level(id) > -INF:
		_water(root, id, g, n)
	for a in s.get("arches", []):
		_arch(root, id, a, s.rock)
	if whimsy:
		WHIMSY.dress(root, id)
	return root


static func _tarn(root: Node3D, t: Vector4) -> void:
	# A frozen pool in the hollow: a disc of moonlit ice, slippery underfoot (the "ice" group, like the Frozen
	# Moment's lake), with frost glowing faintly round its rim
	var y := -t.w + 1.1
	var ice := MeshInstance3D.new()
	ice.name = "Moon Tarn"
	var cm := CylinderMesh.new()
	cm.top_radius = t.z + 1.5
	cm.bottom_radius = t.z + 1.5
	cm.height = 0.2
	cm.radial_segments = 48
	ice.mesh = cm
	var m := ShaderMaterial.new()
	m.resource_name = "Moon Tarn Ice"
	m.shader = TARN_ICE
	m.set_shader_parameter("radius", t.z + 1.5)
	ice.material_override = m
	ice.position = Vector3(t.x, y, t.y)
	root.add_child(ice)
	var body := StaticBody3D.new()
	body.name = "Moon Tarn Ice Body"
	body.add_to_group("ice")
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = t.z + 1.5
	cyl.height = 0.2
	cs.shape = cyl
	body.add_child(cs)
	body.position = ice.position
	root.add_child(body)


static func _water(root: Node3D, id: String, g: PackedFloat32Array, n: int) -> void:
	# The river or bog's surface: a sheet over every cell of the grid that dips below the water, so it fits its banks
	# exactly. It wades like the Void's lake (scripts/land_water.gd)
	var s: Dictionary = SHAPES[id]
	var level := water_level(id)
	var verts := PackedVector3Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			if minf(minf(g[a], g[a + 1]), minf(g[a + n], g[a + n + 1])) > level - 0.05:
				continue
			var x0 := -REACH + i * STEP
			var z0 := -REACH + j * STEP
			if Vector2(x0 + STEP * 0.5, z0 + STEP * 0.5).length() > REACH - 2.0:
				continue
			var p0 := Vector3(x0, 0, z0)
			var p1 := Vector3(x0 + STEP, 0, z0)
			var p2 := Vector3(x0, 0, z0 + STEP)
			var p3 := Vector3(x0 + STEP, 0, z0 + STEP)
			verts.append_array([p0, p1, p2, p1, p3, p2])
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var w := Node3D.new()
	w.set_script(LAND_WATER)
	w.name = "Quarter River" if s.has("river") else "Quarter Bog"
	w.set("quarter_id", id)
	w.position.y = level
	root.add_child(w)
	var mi := MeshInstance3D.new()
	mi.name = "Water Surface"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	if s.has("river"):
		# Clear running water, a little teal, its ripples drifting downstream
		m.resource_name = "River Water"
		m.shader = GARDEN_WATER
		m.set_shader_parameter("flow_dir", Vector2(1.2, 0.0))
		m.set_shader_parameter("shallow", Color(0.42, 0.7, 0.66))
		m.set_shader_parameter("deep", Color(0.12, 0.34, 0.42))
	else:
		# Dark bog water with duckweed, and amber lights glowing down in it (the lantern folk's will-o'-wisps)
		m.resource_name = "Bog Water"
		m.shader = SWAMP_WATER
		m.set_shader_parameter("glow", 1.2)
		m.set_shader_parameter("glow_colour", Color(1.0, 0.62, 0.25))
		m.set_shader_parameter("scum_amount", 0.35)
	mi.material_override = m
	w.add_child(mi)


static func _arch(root: Node3D, id: String, a: Vector3, rock: Color) -> void:
	# A stone arch the wind wore through: a thick ring stood upright, sunk into the sand, solid
	var mi := MeshInstance3D.new()
	mi.name = "Mesa Arch"
	var tm := TorusMesh.new()
	tm.inner_radius = 4.4
	tm.outer_radius = 7.0
	tm.rings = 40
	tm.ring_segments = 16
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.resource_name = "Mesa Arch"
	m.albedo_color = rock.lightened(0.05)
	m.roughness = 0.95
	mi.material_override = m
	mi.position = Vector3(a.x, at(id, a.x, a.y) + 4.2, a.y)
	mi.rotation = Vector3(PI / 2.0, a.z, 0)
	mi.scale = Vector3(1.0, 1.0, 1.25)
	root.add_child(mi)
	mi.create_trimesh_collision()
