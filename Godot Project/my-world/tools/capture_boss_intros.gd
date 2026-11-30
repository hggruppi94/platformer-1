extends SceneTree

# Stills of bosses' first-time intros in their own places (scripts/boss_hud.gd): one picture partway through every shot
# of each intro, and with "frames" in the list, every third drawn frame of it too (for a GIF, in <folder>/<id>_frames).
# The game runs slowed down so a slow window still catches every moment. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_boss_intros.gd -- <output folder> [frames] [ids...]
#
# Your own save and settings are put aside (under their own names) and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.boss_intros_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.boss_intros_capture_backup.cfg"
const PLACES := {
	"time_goblin_boss": "res://scenes/bosses/clock_tower.tscn",
	"crocodillo_boss": "res://scenes/bosses/boulder_canyon.tscn",
	"starhorn": "res://scenes/bosses/skyreach_trail.tscn",
	"frost_gloop": "res://scenes/portal_worlds/frozen_moment.tscn",
	"off_beat": "res://scenes/portal_worlds/rhythm_springs.tscn",
	"the_hush": "res://scenes/portal_worlds/dark_hollow.tscn",
	"gloop_king": "res://scenes/bosses/gloop_kingdom.tscn",
	"dawn_snatcher": "res://scenes/portal_worlds/lanternmoor.tscn",
	"riptide_gloop": "res://scenes/portal_worlds/tide_reef.tscn",
	"stormram": "res://scenes/portal_worlds/glenmoor.tscn",
	"captain_glitch": "res://scenes/portal_worlds/far_future.tscn",
}

var out_dir := "user://boss_intro_shots"
var only: Array = []
var frames := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	for i in range(1, args.size()):
		if args[i] == "frames":
			frames = true
		else:
			only.append(args[i])
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	create_timer(1500.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	root.get_node("Settings").tips = false
	var game := root.get_node("Game")
	game._reset_state()
	game.needs_creator = false
	game.hold_saves = true
	var hud := root.get_node("BossHud")
	hud.intros = false                                  # (played by hand below, once each boss is found)
	for id in PLACES:
		if not only.is_empty() and not only.has(id):
			continue
		game.pending_message = ""
		change_scene_to_file(PLACES[id])
		await _frames(40)
		var e: Dictionary = {}
		for t in hud._tracked:
			if t.id == id:
				e = t
		if e.is_empty():
			print("no ", id, " here")
			continue
		var boss := e.boss as Node3D
		var p := get_first_node_in_group("player") as CharacterBody3D
		var fwd := boss.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.BACK
		var spot := boss.global_position + fwd * clampf(float(e.height) * 2.5, 8.0, 18.0)
		var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 12.0, spot + Vector3.DOWN * 30.0)
		var hit := boss.get_world_3d().direct_space_state.intersect_ray(q)
		p.global_position = (hit.position if hit else spot) + Vector3.UP * 0.5
		p.velocity = Vector3.ZERO
		p.set("_invulnerable_timer", 1.0e6)
		await _frames(10)
		Engine.time_scale = 0.15
		hud._play_intro(e)
		var got := {}
		var n := 0
		if frames:
			DirAccess.make_dir_recursive_absolute("%s/%s_frames" % [out_dir, id])
		for i in 4000:
			await process_frame
			if not hud.intro_playing():
				break
			var c = hud.cut
			var k := int(c._i)
			if k < c.shots.size() and float(c._t) > float(c.shots[k].time) * 0.6 and not got.has(k):
				got[k] = true
				_shot("%s_%d" % [id, k + 1])
			if frames and i % 3 == 0:
				root.get_texture().get_image().save_png("%s/%s_frames/f_%04d.png" % [out_dir, id, n])
				n += 1
		Engine.time_scale = 1.0
	_finish()


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _finish() -> void:
	Engine.time_scale = 1.0
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.rename_absolute(SETTINGS_BACKUP, SETTINGS)
	quit()
