extends SceneTree

# Checks the zoysia grass (2 Dec 2026, scripts/grass_shells.gd, grass_shells.gdshader and the zoysia part of
# ground_surface.gdshader):
# - in the Void and Stars Hollow every ground with the real grass surface gets its fluffy blade layers, all SHELLS of
#   them, using the shell shader, with no shadows and nothing to bump into,
# - the layers take the ground's own colour and path/sand colours (so they stay off the paths),
# - mossy grounds and the old-shader grounds (plazas, floors) get none,
# - on the Simple lighting setting nobody gets them.
# The real surfaces need pictures, which headless runs don't have, so this needs a window (or xvfb-run):
#
#   godot --path "Godot Project/my-world" --script res://tools/test_grass_shells.gd
#
# Your own save and settings are put aside (under their own names) and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.grass_shells_test_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.grass_shells_test_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"
const EARTH := "res://scenes/earth/earth.tscn"

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(300.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	if DisplayServer.get_name() == "headless":
		print("PASS  (skipped: the grass surfaces need a window, run without --headless)")
		_finish()
		return
	var game := root.get_node("Game")
	game._resume = {}
	game.hold_saves = true
	root.get_node("Settings").tips = false
	root.get_node("Settings").lighting = "nice"
	var shells: GDScript = load("res://scripts/grass_shells.gd")

	for path in [TOWN, EARTH]:
		root.get_node("Clock").on_earth = path == EARTH
		change_scene_to_file(path)
		for i in 30:
			await process_frame
		var with := 0
		var without_ok := true
		var bad := ""
		for node in current_scene.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if not mi.has_meta("ground_detail"):
				continue
			var g := mi.material_override as ShaderMaterial
			var grassy: bool = g != null and g.resource_name == "Ground Surface" and int(g.get_shader_parameter("force_layer")) != 1
			var mmi := mi.get_node_or_null(shells.NAME) as MultiMeshInstance3D
			if not grassy:
				if mmi:
					without_ok = false
				continue
			if mmi == null:
				bad = "%s has no blades" % mi.name
				continue
			with += 1
			var sm := mmi.material_override as ShaderMaterial
			if mmi.multimesh.instance_count != shells.SHELLS or mmi.multimesh.mesh != mi.mesh:
				bad = "%s: wrong layers" % mi.name
			elif sm == null or sm.shader != shells.SHADER:
				bad = "%s: not the shell shader" % mi.name
			elif mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				bad = "%s: casts shadows" % mi.name
			elif sm.get_shader_parameter("base") != g.get_shader_parameter("base") \
					or sm.get_shader_parameter("path_tint") != g.get_shader_parameter("path_tint"):
				bad = "%s: not the ground's colours" % mi.name
			elif mmi.find_children("*", "CollisionObject3D", true, false).size() > 0:
				bad = "%s: something to bump into" % mi.name
		var place: String = String(path).get_file().get_basename()
		check(with > 0, "%s: grass grounds get fluffy blade layers (%d)" % [place, with])
		check(bad == "", "%s: every layer set is right %s" % [place, bad])
		check(without_ok, "%s: no blades on mossy or plain grounds" % place)

	# Simple lighting: none
	root.get_node("Settings").lighting = "simple"
	check(not shells.wanted(), "Simple lighting turns the blades off")
	root.get_node("Settings").lighting = "nice"
	check(shells.wanted(), "and Nice turns them back on")

	print("RESULT " + ("PASSED" if failures == 0 else "FAILED (%d)" % failures))
	_finish()


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	quit(1 if failures > 0 else 0)
