extends SceneTree

# The Secret Garden's water in every world (scripts/world_water.gd). Loads a few places the real way and checks:
# their water wears the garden water shader in its own colours, swamps and goo keep theirs, the switch turns it off, and
# recolouring the old material (the seasons, the tide) is followed.
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_world_water.gd
# Never saves (Game.hold_saves).

const GARDEN := "res://scripts/garden_water.gdshader"
var failed := 0


func _initialize() -> void:
	root.get_node("Game").hold_saves = true
	create_timer(600.0, true, false, true).timeout.connect(func() -> void: print("RESULT FAILED (timed out)"); quit(1))
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failed += 1


func _load(path: String) -> void:
	change_scene_to_file(path)
	for i in 30:
		await process_frame
	await create_timer(2.0).timeout


func _waters(scene: Node) -> Array:
	var out := []
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("world_water"):
			out.append(mi)
	return out


func _shader_of(mi: MeshInstance3D) -> ShaderMaterial:
	if mi.material_override is ShaderMaterial:
		return mi.material_override
	for k in mi.mesh.get_surface_count():
		var m := mi.get_surface_override_material(k)
		if m is ShaderMaterial:
			return m
	return null


func _run() -> void:
	var game := root.get_node("Game")
	game.needs_creator = false
	root.get_node("Settings").tips = false
	root.get_node("Clock").set("pulls_home", false)
	var wd := root.get_node("WorldDetail")

	for place in [["res://scenes/town/town.tscn", "Water"], ["res://scenes/earth/earth.tscn", "Pond Water"],
			["res://scenes/portal_worlds/rhythm_springs.tscn", "Sea"], ["res://scenes/portal_worlds/tide_reef.tscn", "Tide Water"],
			["res://scenes/portal_worlds/glenmoor.tscn", "Loch Water"]]:
		await _load(place[0])
		var ws := _waters(current_scene)
		check(ws.size() > 0, "%s: its water wears the garden water (%d surfaces)" % [place[0].get_file(), ws.size()])
		var all_garden := true
		var any_named := false
		for mi in ws:
			var sm := _shader_of(mi)
			if sm == null or sm.shader.resource_path != GARDEN:
				all_garden = false
			var src := mi.get_meta("water_source") as StandardMaterial3D
			if src and src.resource_name == place[1]:
				any_named = true
		check(all_garden, "...every one with the garden water shader")
		check(any_named, "...including its %s" % place[1])
		# Its own colour: the shallows are the old water's colour made a little lighter
		if not ws.is_empty():
			var mi: MeshInstance3D = ws[0]
			var src := mi.get_meta("water_source") as StandardMaterial3D
			var sh: Color = _shader_of(mi).get_shader_parameter("shallow")
			var want := Color(src.albedo_color.r, src.albedo_color.g, src.albedo_color.b).lerp(Color.WHITE, 0.12)
			check(absf(sh.r - want.r) + absf(sh.g - want.g) + absf(sh.b - want.b) < 0.05, "...in its own colours")
			# Recolour the old material, as the seasons do: the water follows
			src.albedo_color = Color(0.82, 0.9, 0.97, 0.97)
			await create_timer(0.6).timeout
			var sm2 := _shader_of(mi)
			check(sm2.get_meta("frozen", false), "...and freezes when its old material is iced over")
		# Nothing upright or swampy changed
		var bad := []
		for mi in ws:
			var size: Vector3 = mi.get_aabb().size * mi.global_transform.basis.get_scale().abs()
			if size.y > 0.25 * minf(size.x, size.z):
				bad.append(mi.name)
		check(bad.is_empty(), "...and nothing upright was changed %s" % [bad])

	await _load("res://scenes/scary_world/scary_world.tscn")
	var swamp_kept := true
	for mi in current_scene.find_children("*", "MeshInstance3D", true, false):
		var sm := _shader_of(mi)
		if sm and sm.resource_name == "Swamp Water" and mi.has_meta("world_water"):
			swamp_kept = false
	check(swamp_kept, "Dusk's Embrace: the swamp keeps its own water")

	# Water freed while its place stays loaded (land streaming out) must not stop the game (Dec 3 2026 crash)
	await _load("res://scenes/earth/earth.tscn")
	var ww := current_scene.get_node_or_null("World Water")
	var before: int = ww.swapped() if ww else 0
	var gone := _waters(current_scene)
	if not gone.is_empty():
		gone[0].free()
	await create_timer(0.6).timeout
	check(ww != null and ww.swapped() == before - 1, "freed water is dropped and the rest carry on (%d -> %d)" % [before, ww.swapped() if ww else -1])

	wd.water = false
	await _load("res://scenes/town/town.tscn")
	check(_waters(current_scene).is_empty(), "with the switch off, the Void's water is as built")
	wd.water = true

	print("RESULT %s (%d failed)" % ["PASSED" if failed == 0 else "FAILED", failed])
	quit(0 if failed == 0 else 1)
