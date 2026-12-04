extends RefCounted
# The land round the Void (Hayden, 2 Dec 2026: "more structural architecture of the world, like how you did in the new
# edges with the fantasy landscapes"). Past the town's walls the ground used to be a flat green plane fading into fog;
# now each side rises into the country of the quarter it leads to, so the town sits in a bowl of real landforms:
#   east  (Dawn)     green terraced hills, like old farm steps
#   south (Noon)     red-rock mesas with layered cliffs and wind-worn arches
#   west  (Dusk)     soft autumn bluffs going orange on their tops
#   north (Midnight) slate highlands with snow, running up into the mountains
# Nobody walks out there (the town's walls stop them), so the rim has no collision: it's one vertex-coloured mesh,
# which scripts/ground_surfaces.gd dresses with the real surfaces like any land. It stays out of the quarters' rings,
# their passes and the Gloop Kingdom's view, so nothing already built is buried.
# Inside the walls a few landforms stand where they fit the place round them (`INNER`): badland hoodoos round Boulder
# Hollow, crags on the east wall either side of the Goblin Clockyard, ice crags under the north mountains.
# And huge floating islands drift over the rim and high over the town (`ISLES`), like the quarters' own.
# Called by scripts/world_detail.gd when the Void loads, before the ground is dressed. Built in about 0.2 s.
# Ideas from ozikazina/Hydra and Guy-Shalev/terrain-generator (MIT: erosion shapes), through quarter_land.gd's noise.

const LAND := preload("res://scripts/quarter_land.gd")
const WHIMSY := preload("res://scripts/land_whimsy.gd")
const CASTLE_LAND := preload("res://scripts/castle_land.gd")

const X_MIN := -150.0                  # the town's bounds (tools/build_town.gd)
const X_MAX := 150.0
const Z_MIN := -260.0
const Z_MAX := 110.0
const MIDDLE := Vector2(0.0, -75.0)    # the middle of the town, for which side a spot is on
const STEP := 4.0                      # metres between the rim's points
const REACH_X := Vector2(-360.0, 360.0)
const REACH_Z := Vector2(-480.0, 340.0)
const BASE := -0.9                     # the rim's foot, just under the town's edge and over the Far Ground (-0.8)
const RISE := 34.0                     # how far out from the wall the land climbs to its full height
# The quarters (quarter_stream.gd STREAMS: centre = mouth + out * 100) and how far round each the rim keeps away
const QUARTERS := {
	"midnight": {"mouth": Vector2(-20, -256), "centre": Vector2(-20, -356)},
	"dawn": {"mouth": Vector2(146, 34), "centre": Vector2(246, 34)},
	"noon": {"mouth": Vector2(124, 106), "centre": Vector2(124, 206)},
	"dusk": {"mouth": Vector2(-146, -222), "centre": Vector2(-246, -222)},
}
const RING_KEEP := Vector2(114.0, 146.0)    # a quarter's ring (106) and a blend out from it
const PASS_KEEP := Vector2(18.0, 38.0)      # either side of a pass's road
const KINGDOM := Vector2(-222.0, -3.0)      # the Gloop Kingdom's view past its gate (gloop_gate_view.gd)
const KINGDOM_KEEP := Vector2(84.0, 112.0)
const GATE := Vector2(-150.0, -3.0)         # the gate's side of the wall, so the kingdom's seen from the road

# Landforms inside the walls: [kind, x, z, size, turn]. Each was checked clear of paths, places people walk to,
# races, trees, lairs and portals (tools/test_void_land.gd checks them again).
const INNER := [
	# Badlands behind Boulder Hollow (-118, -180): hoodoos and a butte on its far side from town
	["hoodoo", -136.0, -196.0, 1.25, 0.3],
	["hoodoo", -128.0, -204.0, 0.9, 1.4],
	["hoodoo", -140.0, -176.0, 1.0, 2.2],
	["butte", -142.0, -232.0, 1.0, 0.6],
	# Crags on the east wall, north and south of the Goblin Clockyard (128, -150)
	["crag", 142.0, -200.0, 1.2, 1.7],
	["crag", 138.0, -124.0, 0.9, 1.5],
	# Ice crags under the north mountains, either side of the Frozen Moment's portal (46, -226)
	["ice", 30.0, -248.0, 1.1, 0.2],
	["ice", 100.0, -232.0, 0.9, 2.6],
]

# Floating islands: over the rim on each side, and a few huge ones high over the town. [look, x, z, height, size, kind]
const ISLES := [
	["dawn", 196.0, -60.0, 46.0, 9.0, "dome"],
	["dawn", 188.0, 110.0, 38.0, 6.5, "twin"],
	["noon", 40.0, 168.0, 44.0, 8.0, "slab"],
	["noon", -60.0, 150.0, 52.0, 12.0, "spire"],
	["dusk", -200.0, -110.0, 40.0, 8.5, "tilted"],
	["dusk", -196.0, 60.0, 34.0, 6.0, "cluster"],
	["midnight", -110.0, -300.0, 70.0, 11.0, "spire"],
	["midnight", 110.0, -296.0, 62.0, 9.0, "dome"],
	# High over the town: well over every building, tower and the mothership's loop
	["dawn", 60.0, -10.0, 128.0, 18.0, "dome"],
	["dusk", -70.0, -140.0, 138.0, 16.0, "slab"],
	["midnight", 20.0, -200.0, 150.0, 14.0, "spire"],
]

static var enabled := true               # tests and before/after pictures can leave the old flat plane
static var last_ms := 0


static func dress(scene: Node) -> Node3D:
	if not enabled or not (scene is Node3D):
		return null
	var old := scene.get_node_or_null("Void Land")
	if old:
		return old
	var t0 := Time.get_ticks_msec()
	var root := Node3D.new()
	root.name = "Void Land"
	scene.add_child(root)
	_rim(root)
	_arches(root)
	_inner(root)
	_isles(root)
	last_ms = Time.get_ticks_msec() - t0
	return root


# --- Which side, and how high -------------------------------------------------------------------------------------

static func outside(x: float, z: float) -> float:
	# How far a spot is outside the town's bounds (0 inside)
	var dx := maxf(maxf(X_MIN - x, x - X_MAX), 0.0)
	var dz := maxf(maxf(Z_MIN - z, z - Z_MAX), 0.0)
	return Vector2(dx, dz).length()


static func sides(x: float, z: float) -> Dictionary:
	# How much of each quarter's country a spot is: east is Dawn, south Noon, west Dusk, north Midnight, blended
	# softly round the corners (the weights add up to 1)
	var a := atan2(z - MIDDLE.y, x - MIDDLE.x)
	var w := {
		"dawn": pow(maxf(cos(a), 0.0), 2.0),
		"noon": pow(maxf(sin(a), 0.0), 2.0),
		"dusk": pow(maxf(-cos(a), 0.0), 2.0),
		"midnight": pow(maxf(-sin(a), 0.0), 2.0),
	}
	var sum := 0.0
	for k in w:
		sum += w[k]
	for k in w:
		w[k] = w[k] / maxf(sum, 0.0001)
	return w


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func keep(x: float, z: float) -> float:
	# 0 where the rim must stay flat (a quarter's ring, its pass, the Gloop Kingdom's view), 1 out in the open
	var p := Vector2(x, z)
	var k := 1.0
	for id in QUARTERS:
		var q: Dictionary = QUARTERS[id]
		k *= LAND._ss(RING_KEEP.x, RING_KEEP.y, p.distance_to(q.centre))
		k *= LAND._ss(PASS_KEEP.x, PASS_KEEP.y, _seg_dist(p, q.mouth, q.centre))
	k *= LAND._ss(KINGDOM_KEEP.x, KINGDOM_KEEP.y, p.distance_to(KINGDOM))
	k *= LAND._ss(PASS_KEEP.x, PASS_KEEP.y, _seg_dist(p, GATE, KINGDOM))
	return k


static func shape(id: String, x: float, z: float) -> float:
	# Each side's landform, before it's faded in from the wall
	match id:
		"dawn":
			var h := 10.0 + 24.0 * LAND.eroded(x, z, 0.011, 5, 11.0)
			return LAND._terrace(h, 3.4)
		"noon":
			# Mesas: the noise pushed through a steep step, so flat tops stand over the dunes on cliff sides
			var m := LAND._ss(0.48, 0.56, LAND.eroded(x, z, 0.009, 4, 23.0))
			var dunes := 2.0 + 3.0 * (0.5 + 0.5 * sin(x * 0.07 + LAND.eroded(x, z, 0.02, 2, 5.0) * 6.0))
			return dunes + m * (24.0 + 6.0 * LAND.eroded(x, z, 0.03, 2, 7.0))
		"dusk":
			return 6.0 + 22.0 * LAND.eroded(x, z, 0.013, 5, 37.0)
		_:
			return 12.0 + 40.0 * LAND.ridged(x, z, 0.011, 51.0) + 8.0 * LAND.eroded(x, z, 0.02, 3, 13.0)


static func height(x: float, z: float) -> float:
	if x > X_MIN and x < X_MAX and z > Z_MIN and z < Z_MAX:
		return BASE                    # (inside the walls the rim isn't drawn; the town's own ground is there)
	var d := outside(x, z)
	# The foot of the slope wanders in and out, so the rim isn't a straight line along the wall
	var wob := (LAND.eroded(x, z, 0.02, 2, 61.0) - 0.5) * 16.0
	var rise := LAND._ss(2.0, RISE, d + wob)
	# Behind the castle the town's ground climbs Bojnice's real hillside (castle_land.gd), so the rim starts from
	# that height along the north wall and runs on out of it
	var edge := CASTLE_LAND.rise(clampf(x, X_MIN, X_MAX), clampf(z, Z_MIN, Z_MAX)) * (1.0 - LAND._ss(0.0, RISE, d))
	if rise <= 0.0:
		return BASE + edge
	var w := sides(x, z)
	var h := 0.0
	for id in w:
		if w[id] > 0.01:
			h += w[id] * shape(id, x, z)
	return BASE + maxf(h * rise * keep(x, z), edge)


static func colour(x: float, z: float, h: float, slope: float) -> Color:
	var w := sides(x, z)
	var c := Color(0, 0, 0)
	for id in w:
		if w[id] > 0.01:
			c += LAND.colour(id, h, slope) * w[id]
	# Its foot fades into the town's own green, so the seam at the wall doesn't show
	var grass := Color(0.36, 0.55, 0.32)
	return grass.lerp(c, LAND._ss(0.6, 6.0, h - BASE))


# --- The rim ------------------------------------------------------------------------------------------------------

static func _rim(root: Node3D) -> void:
	var nx := int((REACH_X.y - REACH_X.x) / STEP) + 1
	var nz := int((REACH_Z.y - REACH_Z.x) / STEP) + 1
	var g := PackedFloat32Array()
	g.resize(nx * nz)
	for j in nz:
		for i in nx:
			g[j * nx + i] = height(REACH_X.x + i * STEP, REACH_Z.x + j * STEP)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	for j in nz:
		for i in nx:
			var x := REACH_X.x + i * STEP
			var z := REACH_Z.x + j * STEP
			var h := g[j * nx + i]
			var hl := g[j * nx + maxi(i - 1, 0)]
			var hr := g[j * nx + mini(i + 1, nx - 1)]
			var hd := g[maxi(j - 1, 0) * nx + i]
			var hu := g[mini(j + 1, nz - 1) * nx + i]
			var nrm := Vector3(hl - hr, STEP * 2.0, hd - hu).normalized()
			verts[j * nx + i] = Vector3(x, h, z)
			norms[j * nx + i] = nrm
			cols[j * nx + i] = colour(x, z, h - BASE, (1.0 - nrm.y) * 3.0)
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			# Only where the land has risen out of the flat (the rest is the Far Ground already), and never inside
			# the town's walls
			var top := maxf(maxf(g[a], g[a + 1]), maxf(g[a + nx], g[a + nx + 1]))
			if top < BASE + 0.35:
				continue
			var cx := REACH_X.x + (i + 0.5) * STEP
			var cz := REACH_Z.x + (j + 0.5) * STEP
			if outside(cx, cz) < 1.0:
				continue
			idx.append_array([a, a + 1, a + nx, a + 1, a + nx + 1, a + nx])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	if idx.size() > 0:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Void Rim Land"
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.resource_name = "Void Rim Land"
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	mi.material_override = m
	root.add_child(mi)
	root.set_meta("rim_triangles", idx.size() / 3)


static func _arches(root: Node3D) -> void:
	# Wind-worn stone arches standing in the red-rock country to the south and south-east, seen from the town's edge
	var spots := [Vector3(-40.0, 150.0, 0.4), Vector3(60.0, 140.0, -0.5), Vector3(200.0, 150.0, 1.0)]
	for s in spots:
		var x: float = s.x
		var z: float = s.y
		if keep(x, z) < 0.9:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Rim Arch"
		var tm := TorusMesh.new()
		tm.inner_radius = 7.5
		tm.outer_radius = 11.5
		tm.rings = 40
		tm.ring_segments = 16
		mi.mesh = tm
		mi.material_override = _mat("Rim Arch", Color(0.74, 0.34, 0.2))
		mi.position = Vector3(x, height(x, z) + 6.0, z)
		mi.rotation = Vector3(PI / 2.0, s.z, 0)
		mi.scale = Vector3(1.0, 1.0, 1.3)
		root.add_child(mi)


# --- Inside the walls ---------------------------------------------------------------------------------------------

static var _mats := {}


static func _mat(key: String, c: Color, rough := 0.95) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = c
	m.roughness = rough
	_mats[key] = m
	return m


static func ground_at(scene: Node, x: float, z: float, skip: Array[RID] = []) -> float:
	# The town's own ground under a spot (a ray down onto the terrain), or 0. `skip`: bodies to look through
	var space := (scene as Node3D).get_world_3d().direct_space_state if scene is Node3D else null
	if space:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 120.0, z), Vector3(x, -30.0, z))
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit:
			return hit.position.y
	return 0.0


static func _inner(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "Landforms"
	root.add_child(holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	for f in INNER:
		var kind: String = f[0]
		var at := Vector3(f[1], 0.0, f[2])
		var size: float = f[3]
		var node := StaticBody3D.new()
		node.name = "Landform %s %d" % [kind.capitalize(), holder.get_child_count() + 1]
		node.set_meta("kind", kind)
		node.set_meta("reach", _reach(kind) * size)
		node.position = at
		node.rotation.y = f[4]
		holder.add_child(node)
		match kind:
			"hoodoo": _hoodoo(node, size, rng)
			"butte": _butte(node, size, rng)
			"crag": _crag(node, size, rng, Color(0.42, 0.4, 0.55), Color(0.55, 0.85, 0.75))
			"ice": _crag(node, size, rng, Color(0.62, 0.74, 0.95), Color(0.9, 0.95, 1.0))
	# Their feet go onto the ground once the town's bodies are in the physics world (a frame on)
	_settle.call_deferred(holder)


static func _reach(kind: String) -> float:
	# How far from its middle a landform's foot reaches, for placement checks
	match kind:
		"hoodoo": return 3.6
		"butte": return 9.0
		"crag": return 7.0
		"ice": return 7.0
	return 5.0


static func _settle(holder: Node3D) -> void:
	if not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	# The town itself (holder <- Void Land <- the scene): current_scene isn't set yet while a scene's loading
	var scene := holder.get_parent().get_parent()
	var skip: Array[RID] = []
	for c in holder.get_children():
		skip.append((c as CollisionObject3D).get_rid())
	for c in holder.get_children():
		var n := c as Node3D
		var r: float = n.get_meta("reach", 4.0)
		# The lowest ground under its foot, so no side floats
		var low := INF
		for k in 8:
			var a := k * TAU / 8.0
			low = minf(low, ground_at(scene, n.position.x + cos(a) * r * 0.7, n.position.z + sin(a) * r * 0.7, skip))
		low = minf(low, ground_at(scene, n.position.x, n.position.z, skip))
		n.position.y = low - 0.4


static func _piece(body: Node3D, mesh: Mesh, m: Material, at: Vector3, rot := Vector3.ZERO, solid := true) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	body.add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_convex_shape()
		cs.position = at
		cs.rotation = rot
		body.add_child(cs)


static func _hoodoo(body: Node3D, size: float, rng: RandomNumberGenerator) -> void:
	# A badland hoodoo: a column of banded soft rock, pinched in its middle, with a hard cap stone balanced on top
	var bands := [Color(0.78, 0.46, 0.3), Color(0.9, 0.66, 0.46), Color(0.7, 0.36, 0.26), Color(0.86, 0.56, 0.38)]
	var y := 0.0
	var tiers := 4
	for t in tiers:
		var cyl := CylinderMesh.new()
		var k := float(t) / tiers
		var r := (2.8 - 1.2 * sin(k * PI) + rng.randf_range(-0.2, 0.2)) * size
		cyl.bottom_radius = r
		cyl.top_radius = r * rng.randf_range(0.8, 0.95)
		cyl.height = rng.randf_range(2.6, 3.6) * size
		cyl.radial_segments = 12
		cyl.rings = 4
		var lumpy := WHIMSY._lumpy(cyl, rng.randi(), 0.35 * size, rng.randf_range(-0.3, 0.3), r)
		_piece(body, lumpy, _mat("Hoodoo Band %d" % (t % bands.size()), bands[t % bands.size()]),
			Vector3(rng.randf_range(-0.2, 0.2), y + cyl.height * 0.5, 0))
		y += cyl.height * 0.92
	var cap := CylinderMesh.new()
	cap.top_radius = 2.4 * size
	cap.bottom_radius = 2.8 * size
	cap.height = 1.3 * size
	cap.radial_segments = 10
	_piece(body, WHIMSY._lumpy(cap, rng.randi(), 0.4 * size, 0.0, 2.6 * size),
		_mat("Hoodoo Cap", Color(0.42, 0.3, 0.3)), Vector3(0.3, y + 0.5 * size, 0), Vector3(0.12, 0, 0.08))


static func _butte(body: Node3D, size: float, rng: RandomNumberGenerator) -> void:
	# A flat-topped butte: layered cliffs standing up out of the ground, with scree round its foot
	var y := 0.0
	var cols := [Color(0.76, 0.42, 0.28), Color(0.88, 0.62, 0.42), Color(0.68, 0.34, 0.24)]
	for t in 3:
		var cyl := CylinderMesh.new()
		cyl.bottom_radius = (8.5 - t * 0.6) * size
		cyl.top_radius = (8.0 - t * 0.7) * size
		cyl.height = 4.2 * size
		cyl.radial_segments = 14
		cyl.rings = 4
		_piece(body, WHIMSY._lumpy(cyl, rng.randi(), 0.8 * size, 0.1, 8.0 * size),
			_mat("Butte Band %d" % t, cols[t]), Vector3(0, y + cyl.height * 0.5, 0))
		y += cyl.height * 0.95
	var top := SphereMesh.new()
	top.radius = 6.4 * size
	top.height = 1.6 * size
	top.is_hemisphere = true
	_piece(body, WHIMSY._lumpy(top, rng.randi(), 0.3 * size, 0.0, 6.0 * size),
		_mat("Butte Top", Color(0.62, 0.66, 0.34)), Vector3(0, y - 0.2, 0), Vector3.ZERO, false)
	for s in 6:
		var a := s * TAU / 6.0 + rng.randf_range(-0.3, 0.3)
		var rock := SphereMesh.new()
		rock.radius = rng.randf_range(0.8, 1.6) * size
		rock.height = rock.radius * 1.4
		rock.radial_segments = 8
		rock.rings = 4
		_piece(body, WHIMSY._lumpy(rock, rng.randi(), rock.radius * 0.3, 0.0, rock.radius), _mat("Butte Band 0", cols[0]),
			Vector3(cos(a) * 9.2 * size, rock.radius * 0.4, sin(a) * 9.2 * size), Vector3.ZERO, false)


static func _crag(body: Node3D, size: float, rng: RandomNumberGenerator, rock: Color, glint: Color) -> void:
	# A cluster of tall leaning shards of rock (or ice), the tallest in the middle, with glowing crystal veins
	var m := _mat("Crag %s" % rock.to_html(false), rock)
	var g := StandardMaterial3D.new()
	g.resource_name = "Crag Vein"
	g.albedo_color = glint
	g.emission_enabled = true
	g.emission = glint
	g.emission_energy_multiplier = 1.2
	for s in 5:
		var tall := (s == 0)
		var cone := CylinderMesh.new()
		cone.bottom_radius = (3.4 if tall else rng.randf_range(1.6, 2.6)) * size
		cone.top_radius = 0.25 * size
		cone.height = (14.0 if tall else rng.randf_range(6.0, 10.0)) * size
		cone.radial_segments = 6
		cone.rings = 4
		var a := s * TAU / 4.0 + rng.randf_range(-0.4, 0.4)
		var off := Vector3.ZERO if tall else Vector3(cos(a), 0, sin(a)) * rng.randf_range(3.0, 4.6) * size
		var lean := Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12))
		if not tall:
			lean.x += -sin(a) * 0.22
			lean.z += cos(a) * 0.22
		_piece(body, WHIMSY._lumpy(cone, rng.randi(), 0.35 * size, rng.randf_range(-0.5, 0.5), cone.bottom_radius),
			m, off + Vector3(0, cone.height * 0.45, 0), lean)
		var vein := CylinderMesh.new()
		vein.bottom_radius = 0.18 * size
		vein.top_radius = 0.05 * size
		vein.height = cone.height * 0.6
		vein.radial_segments = 4
		vein.rings = 1
		_piece(body, vein, g, off + Vector3(cone.bottom_radius * 0.55, cone.height * 0.35, 0), lean, false)


# --- Floating islands ---------------------------------------------------------------------------------------------

static func _isles(root: Node3D) -> void:
	var group := Node3D.new()
	group.name = "Void Isles"
	root.add_child(group)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in ISLES.size():
		var s: Array = ISLES[i]
		var look: Dictionary = WHIMSY.LOOKS[s[0]]
		var x: float = s[1]
		var z: float = s[2]
		var size: float = s[4]
		var kind: String = s[5]
		var g := Node3D.new()
		g.name = "Void Isle %d" % (i + 1)
		var ground := maxf(height(x, z), 0.0) if outside(x, z) > 0.0 else 0.0
		g.position = Vector3(x, ground + float(s[3]), z)
		g.rotation.y = rng.randf() * TAU
		g.set_meta("kind", kind)
		group.add_child(g)
		var body := Node3D.new()
		body.name = "Isle Body"
		match kind:
			"spire": body.scale = Vector3(0.7, 1.4, 0.7)
			"slab": body.scale = Vector3(1.7, 0.6, 1.4)
			"tilted": body.rotation = Vector3(0.45, 0, 0.2)
		g.add_child(body)
		var rock := WHIMSY._solid("Floating Isle Rock " + s[0], look.under, 0.95)
		var grass := WHIMSY._solid("Floating Isle Grass " + s[0], look.top, 0.9)
		match kind:
			"twin":
				WHIMSY._isle_lump(body, rock, grass, "dome", size * 0.8, Vector3(-size * 0.55, 0, 0), rng)
				WHIMSY._isle_lump(body, rock, grass, "dome", size * 0.55, Vector3(size * 0.75, -size * 0.35, 0), rng)
			"cluster":
				WHIMSY._isle_lump(body, rock, grass, "dome", size * 0.65, Vector3.ZERO, rng)
				for c in 3:
					var ca := c * TAU / 3.0
					WHIMSY._isle_lump(body, rock, grass, "dome", size * 0.3,
						Vector3(cos(ca) * size * 1.1, -size * 0.5, sin(ca) * size * 1.1), rng)
			_:
				WHIMSY._isle_lump(body, rock, grass, kind, size, Vector3.ZERO, rng)
		# A fall of light off the rim ones' edges (the ones over the town would pour onto the roofs)
		if outside(x, z) > 0.0:
			var curtain := CylinderMesh.new()
			curtain.top_radius = size * 0.12
			curtain.bottom_radius = size * 0.22
			curtain.height = float(s[3]) * 0.6
			curtain.radial_segments = 8
			curtain.cap_top = false
			curtain.cap_bottom = false
			WHIMSY._mesh(g, "Isle Lightfall", curtain, WHIMSY._lightfall(look.fall),
				Vector3(size * 0.9, -curtain.height * 0.5, 0))
