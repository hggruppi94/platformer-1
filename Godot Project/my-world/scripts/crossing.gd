extends "res://scripts/landmark.gd"

# A Crossing (scripts/quarters.gd): the arch between the Void and one of the clock quarters. In the Void it stands out
# at that side of the town, its front looking back in at the town; in a quarter (scripts/quarter_level.gd) it's the
# way back. Two baked arch towers and a banner (the race start arch's: tools/build_prop_void_gate.py), a shimmer of
# the quarter's frozen sky hanging in the arch, the faction's crest over it and the hour on the banner.
# build(true) makes the quarter's side (the way back to the Void).

const USE_SPOT := preload("res://scripts/use_spot.gd")
const TOWER := "res://models/props/race/arch_tower.glb"
const BANNER := "res://models/props/race/arch_banner.glb"
const BANNER_HALF := 6.2                         # the model banner's half width (detail_props.gd ARCH_BANNER_HALF)
const HALF := 4.2                                # half the way through, between the towers' middles

var quarter := ""
var way_back := false


func build(back: bool) -> void:
	way_back = back
	var q: Dictionary = Quarters.info(quarter)
	var body := StaticBody3D.new()
	body.name = "Crossing Walls"
	add_child(body)
	var tower_m := load(TOWER) as PackedScene
	var banner_m := load(BANNER) as PackedScene
	for side in [-1.0, 1.0]:
		if tower_m:
			var t := tower_m.instantiate() as Node3D
			t.name = "Tower %s" % ("L" if side < 0 else "R")
			t.position.x = side * HALF
			add_child(t)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.4, 7.0, 1.4)
		cs.shape = bs
		cs.position = Vector3(side * HALF, 3.5, 0)
		body.add_child(cs)
	if banner_m:
		var b := banner_m.instantiate() as Node3D
		b.name = "Banner"
		b.scale.x = HALF / BANNER_HALF
		add_child(b)
	# The shimmer: the quarter's sky (or, from inside, the Void's green) hanging in the arch. A glow, so never baked.
	var veil := MeshInstance3D.new()
	veil.name = "Shimmer"
	var pm := QuadMesh.new()
	pm.size = Vector2(HALF * 2.0 - 1.2, 5.2)
	veil.mesh = pm
	veil.position = Vector3(0, 2.7, 0)
	var vm := StandardMaterial3D.new()
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sky: Color = Color(0.55, 0.95, 0.6) if back else q.colour
	vm.albedo_color = Color(sky.r, sky.g, sky.b, 0.45)
	vm.emission_enabled = true
	vm.emission = sky
	vm.emission_energy_multiplier = 0.6
	vm.resource_name = "Crossing Shimmer"
	veil.material_override = vm
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)
	var crest := crest_model(str(q.crest), q.glow)
	crest.name = "Crest"
	crest.position = Vector3(0, 8.6, 0)
	add_child(crest)
	var sign := Label3D.new()
	sign.name = "Crossing Sign"
	sign.text = "THE VOID" if back else str(q.hour).to_upper()
	sign.font_size = 72
	sign.pixel_size = 0.01
	sign.outline_size = 14
	sign.modulate = q.trim
	sign.outline_modulate = Color(0.08, 0.05, 0.15)
	sign.position = Vector3(0, 6.55, 0.45)
	sign.double_sided = false                    # (the back has its own, so they don't show through each other)
	add_child(sign)
	var back_sign := sign.duplicate() as Label3D
	back_sign.name = "Crossing Sign Back"
	back_sign.position = Vector3(0, 6.55, -0.45)
	back_sign.rotation.y = PI
	add_child(back_sign)
	var offer := func() -> String:
		return "cross back to the Void" if way_back else "cross into %s" % str(q.name)
	var act := func() -> void:
		if way_back:
			Quarters.leave(quarter)
		else:
			Quarters.enter(quarter)
	var spot := USE_SPOT.make(Vector3(0, 0, 1.0), offer, act, 2.8, 2.6)
	spot.name = "Crossing Spot"
	add_child(spot)


static func _glow(c: Color, energy := 1.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.resource_name = "Crest Glow"
	return m


static func _part(parent: Node3D, mesh: Mesh, m: Material, at: Vector3, rot := Vector3.ZERO, scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	mi.scale = scale
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func crest_model(kind: String, c: Color) -> Node3D:
	# A faction's crest, all glow (glows stay crisp, never baked): about 3 m across, facing +Z
	var g := Node3D.new()
	var m := _glow(c)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	var ray := BoxMesh.new()
	ray.size = Vector3(0.22, 0.9, 0.18)
	match kind:
		"moon":
			# A crescent: a bright disc with a dark one over most of it, and three little stars
			_part(g, ball, m, Vector3.ZERO, Vector3.ZERO, Vector3(1.2, 1.2, 0.3))
			_part(g, ball, _glow(Color(0.05, 0.06, 0.18), 0.0), Vector3(0.45, 0.2, 0.12), Vector3.ZERO, Vector3(1.0, 1.0, 0.3))
			for s in [Vector3(1.4, 0.9, 0), Vector3(1.8, -0.3, 0), Vector3(1.1, -1.0, 0)]:
				_part(g, StarBubble.star_mesh(), m, s, Vector3(PI / 2.0, 0, 0), Vector3.ONE * 0.35)
		"sunrise":
			# Half a sun on a line, rays fanning up
			var half := CylinderMesh.new()
			half.top_radius = 1.1
			half.bottom_radius = 1.1
			half.height = 0.3
			var disc := Node3D.new()
			g.add_child(disc)
			_part(disc, half, m, Vector3(0, -0.4, 0), Vector3(PI / 2.0, 0, 0))
			_part(g, BoxMesh.new(), _glow(c.lightened(0.3)), Vector3(0, -0.45, 0.1), Vector3.ZERO, Vector3(3.6, 0.15, 0.2))
			for k in 7:
				var a := PI * (k + 0.5) / 7.0
				_part(g, ray, m, Vector3(cos(a) * 1.65, -0.4 + sin(a) * 1.65, 0), Vector3(0, 0, a - PI / 2.0))
		"sun":
			_part(g, ball, m, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.0, 0.35))
			for k in 10:
				var a := TAU * k / 10.0
				_part(g, ray, m, Vector3(cos(a) * 1.55, sin(a) * 1.55, 0), Vector3(0, 0, a - PI / 2.0))
		"lantern":
			var body := CylinderMesh.new()
			body.top_radius = 0.55
			body.bottom_radius = 0.65
			body.height = 1.5
			body.radial_segments = 6
			_part(g, body, m, Vector3.ZERO)
			var cap := CylinderMesh.new()
			cap.top_radius = 0.1
			cap.bottom_radius = 0.8
			cap.height = 0.5
			cap.radial_segments = 6
			var dark := _glow(c.darkened(0.6), 0.2)
			_part(g, cap, dark, Vector3(0, 1.0, 0))
			_part(g, cap, dark, Vector3(0, -0.95, 0), Vector3(PI, 0, 0), Vector3(0.9, 0.4, 0.9))
			var ring := TorusMesh.new()
			ring.inner_radius = 0.18
			ring.outer_radius = 0.3
			_part(g, ring, dark, Vector3(0, 1.4, 0), Vector3(PI / 2.0, 0, 0))
	return g
