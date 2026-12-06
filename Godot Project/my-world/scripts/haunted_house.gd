extends RefCounted

# The Haunted House's new look (Hayden's pick, 5 Dec 2026): a cracked purple dome on a tower, wrapped in black vines,
# its round windows glowing green. It's put over the builder's boxy house (tools/build_town.gd _haunted_house) at load
# time by scripts/building_models.gd, the way the other picked buildings are.
#
# The picture had green smoke pouring round its foot and out of its chimney. That smoke was cut out of the model
# (tools/prep_haunted_house.py) because Hayden wanted the mist to move in the game, so here it's made of particles:
# a low ring of mist curling round the foot, and a thin plume drifting up out of the chimney.
#
# Everything the builder made that isn't the house's own outside stays: the doorway (and its quest lock in
# scripts/episodes.gd), the green light, the "For Sale!" sign and the dead trees in the yard. Its collision is made to
# match the round tower: the old box and the old corner tower's post would leave you bumping into thin air.

const WATCH := preload("res://scripts/batch_watch.gd")
const MODEL := "res://models/buildings/void_town/haunted_house.glb"
const OLD_META := "detail_prop_old"
const OUTSIDE := ["Haunted Wall", "Haunted Roof", "Haunted Window", "Haunted Plank"]
# The model's front sits this far forward of the old house's middle, so its doorway is where the old door trigger is
const MODEL_AT := Vector3(0, 0, 0.8)
const FOOT_R := 4.5                         # the tower's radius at the foot (tools/prep_haunted_house.py prints FOOT)
const CHIMNEY := Vector3(3.2, 13.8, 0.8)    # the chimney's mouth, in the house's space (with MODEL_AT added)


static func dress(scene: Node) -> bool:
	var g := scene.get_node_or_null("Haunted House") as Node3D
	if g == null or g.has_node("Building Model") or not ResourceLoader.exists(MODEL):
		return false
	for c in g.get_children():
		var mi := c as MeshInstance3D
		if mi and mi.material_override and mi.material_override.resource_name in OUTSIDE:
			WATCH.set_layers(mi, 0)
			mi.set_meta(OLD_META, true)
		var body := c as StaticBody3D
		if body:
			var cs := body.get_child(0) as CollisionShape3D if body.get_child_count() > 0 else null
			if cs and cs.shape is BoxShape3D:
				# The house's walls: a round tower now
				var cyl := CylinderShape3D.new()
				cyl.radius = FOOT_R
				cyl.height = 9.0
				cs.shape = cyl
				body.position = Vector3(0, 4.5, MODEL_AT.z)
			elif cs and cs.shape is CylinderShape3D:
				# The old corner tower: the new house has none
				cs.disabled = true
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	model.name = "Building Model"
	model.position = MODEL_AT
	g.add_child(model)
	var foot := _mist(18, 7.0, Vector3(0, 0.3, MODEL_AT.z))
	foot.name = "Foot Mist"
	var pm := foot.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = FOOT_R + 1.2
	pm.emission_ring_inner_radius = FOOT_R - 0.2
	pm.emission_ring_height = 0.3
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 80.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.3
	pm.gravity = Vector3(0, 0.05, 0)
	g.add_child(foot)
	var plume := _mist(10, 6.0, CHIMNEY)
	plume.name = "Chimney Mist"
	var pp := plume.process_material as ParticleProcessMaterial
	pp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pp.emission_sphere_radius = 0.3
	pp.direction = Vector3(0.3, 1, 0)
	pp.spread = 12.0
	pp.initial_velocity_min = 0.6
	pp.initial_velocity_max = 0.9
	pp.gravity = Vector3(0.15, 0.1, 0)
	pp.scale_min = 0.5
	pp.scale_max = 0.8
	g.add_child(plume)
	return true


static func _mist(amount: int, life: float, at: Vector3) -> GPUParticles3D:
	# Soft green puffs that swell and fade as they drift, in world space so they trail off when the wind's from the side
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life                      # already misty when you arrive
	p.position = at
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 14, 20))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 1.4))
	var gc := CurveTexture.new()
	gc.curve = grow
	pm.scale_curve = gc
	var fade := Gradient.new()
	fade.set_color(0, Color(0.5, 1.0, 0.6, 0.0))
	fade.set_color(1, Color(0.4, 0.9, 0.55, 0.0))
	fade.add_point(0.25, Color(0.5, 1.0, 0.6, 0.35))
	fade.add_point(0.7, Color(0.45, 0.95, 0.55, 0.22))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(3.2, 2.4)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Haunted Mist"
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.disable_receive_shadows = true
	# A soft round puff, made here (no picture file needed)
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var pg := Gradient.new()
	pg.set_color(0, Color(1, 1, 1, 1))
	pg.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = pg
	mat.albedo_texture = puff
	quad.material = mat
	p.draw_pass_1 = quad
	return p
