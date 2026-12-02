extends Node3D

# Builds the town's trees when the scene loads (MultiMesh data can't be baked from a headless build).
# Positions/sizes/colors and the look (bark, glow, canopy shape) are written by tools/build_town.gd.
#
# The Void's trees are sparkly alien trees, in three kinds picked from each tree's spot so a rebuild keeps them:
# orb trees (a straight stalk with a glowing ball centred on top and two matching little ones on side branches),
# spire trees (three twisted, faceted cones stacked up like a crystal fir) and parasol trees (a tall stalk under a
# wide flat cap with glowing bulbs hanging round its edge). Their canopies shimmer, glow at the rim and glitter with
# specks of light, and twinkles from a pixelfx sprite sheet (scenes/town/tree_twinkle.png, effect pickups/tree-twinkle)
# wink on and off round each one. Nothing here is solid, as before.
#
# A tree whose stalk or canopy would stand in something solid (a building, a fence, a rail...) is left out when the
# world loads (scripts/plant_clearance.gd; Hayden's day 1 playtest, 11 Nov 2026: trees clipping through things).

@export var positions: PackedVector3Array
@export var sizes: PackedFloat32Array
@export var colors: PackedColorArray
@export var bark_color := Color(0.45, 0.3, 0.18)
@export var glow := 0.0                    # how much the canopies light up in their own colour
@export var canopy_stretch := 1.15         # canopy height / width

const PlantClearance := preload("res://scripts/plant_clearance.gd")

enum Kind { ORB, SPIRE, PARASOL }
const TWINKLES_PER_TREE := 4                    # halved (Hayden: half as many sprites)
const TWINKLE_SHEET := preload("res://scenes/town/tree_twinkle.png")

# The canopy: its own colour lit a little brighter at the top, a glowing rim, a slow shimmer of light rolling up
# through it, and specks that flash white one at a time. The specks are cells of a grid in the shape's own space,
# so they stay put on the canopy as the camera moves; each tree's position seeds them so no two trees match.
const LEAVES_SHADER := """shader_type spatial;
render_mode cull_back;
uniform float glow = 0.0;
uniform float specks = 1.0;
uniform bool detailed = false;   // baked detail (scripts/detail_props.gd dress_nature): tint, normal map, AO
uniform sampler2D detail_tint : source_color, hint_default_white;
uniform sampler2D detail_normal : hint_normal;
uniform sampler2D detail_orm : hint_default_white;
uniform float detail_gain = 1.0;  // the tint baked pale; this brings its middle back to 1, so colours stay as they were
// How much of the baked detail shows. All of it made the glowing orb canopies blotchy and lost their smooth glow (the
// before/after check, 28 Nov 2026), so they keep under half of it: enough to read as scales up close.
uniform float detail_strength = 0.4;
varying vec3 local_pos;
varying float seed;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	local_pos = VERTEX;
	seed = hash(floor(MODEL_MATRIX[3].xyz * 3.0));
}

void fragment() {
	vec3 base = COLOR.rgb;
	float up = clamp(local_pos.y * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = base * mix(0.55, 1.1, up);
	ROUGHNESS = 0.35;
	SPECULAR = 0.7;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float shimmer = 0.75 + 0.35 * sin(TIME * 0.9 - local_pos.y * 4.0 + seed * 6.283);
	// Soft swirling bands of lighter colour, turning slowly round the canopy
	float swirl = smoothstep(0.55, 1.0, sin(atan(local_pos.z, local_pos.x) * 3.0 + local_pos.y * 5.0 + TIME * 0.4 + seed * 6.283));
	ALBEDO = mix(ALBEDO, mix(base, vec3(1.0), 0.45), swirl * 0.35);
	vec3 cell = floor(local_pos * 9.0);
	float h = hash(cell + seed * 17.0);
	float d = length(fract(local_pos * 9.0) - 0.5);
	float flash = pow(max(sin(TIME * (1.2 + h * 2.5) + h * 40.0), 0.0), 8.0);
	float speck = step(0.72, h) * smoothstep(0.32, 0.04, d) * flash * specks;
	EMISSION = base * glow * shimmer * (1.0 + swirl * 0.5) + mix(base, vec3(1.0), 0.4) * rim * 1.1
		+ vec3(1.0, 0.97, 1.0) * speck * 5.0;
	if (detailed) {
		ALBEDO *= mix(vec3(1.0), texture(detail_tint, UV).rgb * detail_gain, detail_strength);
		NORMAL_MAP = texture(detail_normal, UV).rgb;
		NORMAL_MAP_DEPTH = detail_strength;
		AO = mix(1.0, texture(detail_orm, UV).r, detail_strength);
		AO_LIGHT_AFFECT = 0.7 * detail_strength;
	}
}"""

# A twinkle: a camera-facing quad playing the sprite sheet's 16 frames once, then nothing until its next turn.
# INSTANCE_CUSTOM holds when in its own cycle it starts (x, 0..1) and how long the cycle is (y, seconds).
const TWINKLE_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D sheet : source_color, filter_nearest;
uniform float frame_time = 0.05;
uniform float far = 110.0;
varying float frame;
varying float fade;

void vertex() {
	float period = max(INSTANCE_CUSTOM.y, 0.8);
	float t = mod(TIME + INSTANCE_CUSTOM.x * period, period);
	frame = floor(t / frame_time);
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * scale.x, INV_VIEW_MATRIX[1] * scale.y,
		INV_VIEW_MATRIX[2] * scale.z, MODEL_MATRIX[3]);
	float dist = length((VIEW_MATRIX * MODEL_MATRIX[3]).xyz);
	fade = 1.0 - smoothstep(far * 0.7, far, dist);
}

void fragment() {
	if (frame > 15.5) {
		discard;
	}
	vec2 cell = vec2(mod(frame, 4.0), floor(frame / 4.0));
	vec4 tex = texture(sheet, (UV + cell) / 4.0);
	ALBEDO = tex.rgb * mix(vec3(1.0), COLOR.rgb, 0.5) * 2.6;
	ALPHA = tex.a * fade;
}"""

# Filled in _ready: what each tree is made of, so tests and tools can look without reading MultiMeshes (which are
# empty when headless).
var kinds: PackedInt32Array
var twinkle_spots: PackedVector3Array
var left_out: PackedInt32Array            # trees not grown because something solid is where they'd stand
const RECHECK := [1.0, 4.0]               # seconds after loading to look again (recheck())
var _parts := {}                          # tree index -> its [first, one past last] instance in each MultiMesh
var _orbs: Array[Transform3D] = []
var _cones: Array[Transform3D] = []
var _stalks: Array[Transform3D] = []


static func kind_of(p: Vector3) -> Kind:
	# From the spot, not the index, so a tree keeps its kind if the builder adds or drops others.
	var h := absi(int(floor(p.x * 7.31)) * 73856093 ^ int(floor(p.z * 5.17)) * 19349663)
	return (h % 3) as Kind


func _ready() -> void:
	var orbs: Array[Transform3D] = []        # orb tree balls, parasol caps and bulbs: spheres
	var orb_colors: Array[Color] = []
	var cones: Array[Transform3D] = []       # spire tiers
	var cone_colors: Array[Color] = []
	var stalks: Array[Transform3D] = []      # trunks and branches
	var twinkles: Array[Transform3D] = []
	var twinkle_colors: Array[Color] = []
	var twinkle_custom: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	kinds.resize(positions.size())
	for i in positions.size():
		var p := positions[i]
		var s := sizes[i]
		var c := colors[i]
		rng.seed = hash(Vector2i(roundi(p.x * 10.0), roundi(p.z * 10.0)))
		var kind := kind_of(p)
		kinds[i] = kind
		var spin := rng.randf() * TAU
		var surface: Array[Vector3] = []      # points on this tree's canopy for its twinkles
		var had := [orbs.size(), cones.size(), stalks.size()]
		match kind:
			Kind.ORB:
				# A straight stalk with a big ball centred on top, and two matching branches straight out either side
				# with matching little balls (Hayden, 19 Nov 2026: the balls looked off centre and lopsided when the
				# stalk leant and the two branches came off at odd angles, heights and sizes).
				var h := 2.0 + s * 1.5
				var top := p + Vector3(0, h, 0)
				stalks.append(_stalk(p + Vector3(0, -0.3, 0), top, 1.0))
				var r := s * 0.85
				var ball := top + Vector3(0, r * 0.6, 0)
				orbs.append(Transform3D(Basis().scaled(Vector3(r, r * 1.05, r)), ball))
				orb_colors.append(c)
				surface.append_array(_on_ball(ball, Vector3(r, r * 1.05, r), 4, rng))
				var from := p + Vector3(0, h * 0.56, 0)
				var br := s * 0.37
				for side in [-1.0, 1.0]:
					var out: Vector3 = Vector3(cos(spin), 0, sin(spin)) * float(side)
					var to := from + out * s * 0.8 + Vector3(0, s * 0.55, 0)
					stalks.append(_stalk(from, to, 0.45))
					orbs.append(Transform3D(Basis().scaled(Vector3.ONE * br), to + Vector3(0, br * 0.5, 0)))
					orb_colors.append(_shifted(c, 0.12 * side))
					surface.append_array(_on_ball(to + Vector3(0, br * 0.5, 0), Vector3.ONE * br, 2, rng))
			Kind.SPIRE:
				# Three faceted cones stacked straight up the middle, each turned against the last so the spire
				# twists, on a short trunk, with a glowing star ball centred on its tip (Hayden, 19 Nov 2026: the
				# cones used to be nudged off the middle too, which left the stack and its ball off centre)
				var base_y := 0.9 + s * 0.2
				stalks.append(_stalk(p + Vector3(0, -0.3, 0), p + Vector3(0, base_y + 0.4, 0), 1.0))
				var y := base_y
				for tier in 3:
					var w := s * (1.05 - tier * 0.27)
					var th := s * canopy_stretch * (0.75 - tier * 0.1)
					var basis := Basis(Vector3.UP, spin + tier * 1.1).scaled(Vector3(w, th, w))
					cones.append(Transform3D(basis, p + Vector3(0, y + th * 0.5, 0)))
					cone_colors.append(_shifted(c, tier * 0.06))
					surface.append_array(_on_cone(p + Vector3(0, y, 0), w, th, 3 - int(tier == 2), rng))
					y += th * 0.6
				var tip := p + Vector3(0, y + s * canopy_stretch * 0.2, 0)
				orbs.append(Transform3D(Basis().scaled(Vector3.ONE * s * 0.16), tip))
				orb_colors.append(_shifted(c, 0.5).lightened(0.45))
			Kind.PARASOL:
				# A tall stalk, a wide flat cap, and glowing bulbs hanging round its edge
				var h := 2.6 + s * 1.5
				var top := p + Vector3(0, h, 0)
				stalks.append(_stalk(p + Vector3(0, -0.3, 0), top, 0.9))
				var w := s * 1.45
				var cap := Vector3(w, s * 0.5, w)
				orbs.append(Transform3D(Basis().scaled(cap), top))
				orb_colors.append(c)
				surface.append_array(_on_ball(top, cap, 5, rng, true))
				var bulb_color := _shifted(c, 0.5).lightened(0.3)
				var bulbs := 6 + int(s * 2.0)
				for b in bulbs:
					var a := spin + TAU * b / bulbs
					# Every bulb hangs the same depth, evenly round the rim (Hayden, 19 Nov 2026: random depths
					# looked lopsided)
					var hang := top + Vector3(cos(a) * w * 0.82, -s * 0.25 - 0.3, sin(a) * w * 0.82)
					orbs.append(Transform3D(Basis().scaled(Vector3.ONE * s * 0.13), hang))
					orb_colors.append(bulb_color)
					if b % 2 == 0:
						surface.append(hang)
		if not _room_for(orbs.slice(had[0]), cones.slice(had[1]), stalks.slice(had[2])):
			orbs.resize(had[0])
			orb_colors.resize(had[0])
			cones.resize(had[1])
			cone_colors.resize(had[1])
			stalks.resize(had[2])
			left_out.append(i)
			continue
		var tw_from := twinkles.size()
		# Twinkles: on the canopy, each with its own start and a cycle of 1.4 to 3 s, a bit bigger on big trees
		for t in mini(surface.size(), TWINKLES_PER_TREE):
			var at: Vector3 = surface[t]
			twinkles.append(Transform3D(Basis().scaled(Vector3.ONE * (1.1 + s * 0.45)), at))
			twinkle_colors.append(c.lightened(0.4))
			twinkle_custom.append(Color(rng.randf(), rng.randf_range(1.4, 3.0), 0, 0))
			twinkle_spots.append(at)
		_parts[i] = [[had[0], orbs.size()], [had[1], cones.size()], [had[2], stalks.size()], [tw_from, twinkles.size()]]

	var leaves := ShaderMaterial.new()
	leaves.shader = Shader.new()
	leaves.shader.code = LEAVES_SHADER
	leaves.set_shader_parameter("glow", glow)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = bark_color
	bark.roughness = 0.6
	bark.emission_enabled = true
	bark.emission = bark_color.lightened(0.2)
	bark.emission_energy_multiplier = 0.3
	var sparkle := ShaderMaterial.new()
	sparkle.shader = Shader.new()
	sparkle.shader.code = TWINKLE_SHADER
	sparkle.set_shader_parameter("sheet", TWINKLE_SHEET)

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 7                    # few sides, so the spires look cut like crystal
	cone.rings = 1
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.12
	stalk.bottom_radius = 0.22
	stalk.height = 1.0
	stalk.radial_segments = 6
	var quad := QuadMesh.new()

	_add("Canopies", sphere, orbs, orb_colors, leaves)
	_add("Spires", cone, cones, cone_colors, leaves)
	_add("Trunks", stalk, stalks, [], bark)
	var tw := _add("Twinkles", quad, twinkles, twinkle_colors, sparkle, twinkle_custom)
	tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orbs = orbs
	_cones = cones
	_stalks = stalks
	# Things put into the world just after it loads (boosters, the bosses' yards, quest props...): look again once
	# they're in, and take away any tree they've landed on
	for wait in RECHECK:
		get_tree().create_timer(wait).timeout.connect(recheck)


func recheck() -> void:
	if not is_inside_tree():
		return
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -500, 0))
	for i in _parts.keys():
		var r: Array = _parts[i]
		if not _room_for(_orbs.slice(r[0][0], r[0][1]), _cones.slice(r[1][0], r[1][1]), _stalks.slice(r[2][0], r[2][1])):
			for k in 4:
				var mm := (get_node(["Canopies", "Spires", "Trunks", "Twinkles"][k]) as MultiMeshInstance3D).multimesh
				for j in range(r[k][0], r[k][1]):
					mm.set_instance_transform(j, hidden)
			_parts.erase(i)
			left_out.append(i)


func _add(node_name: String, mesh: Mesh, xforms: Array[Transform3D], cols: Array, mat: Material,
		custom: Array = []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, custom[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	add_child(inst)
	return inst


func _room_for(balls: Array, spires: Array, sticks: Array) -> bool:
	# Nothing solid where this tree's balls, cones or stalks would be (boxes a bit inside each shape)
	for xf in balls:
		if not PlantClearance.instance_clear(self, xf, Vector3(1.1, 1.1, 1.1)):
			return false
	for xf in spires:
		if not PlantClearance.instance_clear(self, xf, Vector3(1.0, 0.8, 1.0)):
			return false
	for xf in sticks:
		if not PlantClearance.instance_clear(self, xf, Vector3(0.3, 0.85, 0.3)):
			return false
	return true


func _stalk(from: Vector3, to: Vector3, thick: float) -> Transform3D:
	# A unit cylinder stretched from one point to another (its own y axis runs along it)
	var along := to - from
	var y := along.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	return Transform3D(Basis(x * thick, y * along.length(), z * thick), (from + to) * 0.5)


func _shifted(c: Color, hue: float) -> Color:
	return Color.from_hsv(fposmod(c.h + hue, 1.0), c.s, c.v, c.a)


func _on_ball(centre: Vector3, radii: Vector3, n: int, rng: RandomNumberGenerator, top_only := false) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for k in n:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3 if not top_only else 0.2, 1), rng.randf_range(-1, 1))
		out.append(centre + dir.normalized() * radii * 1.05)
	return out


func _on_cone(base: Vector3, w: float, h: float, n: int, rng: RandomNumberGenerator) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for k in n:
		var up := rng.randf_range(0.1, 0.7)
		var a := rng.randf() * TAU
		out.append(base + Vector3(cos(a) * w * (1.0 - up) * 1.05, h * up, sin(a) * w * (1.0 - up) * 1.05))
	return out
