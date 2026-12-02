extends SceneTree

# A picture of the whole Void from straight above (2 Dec 2026), for planning where its landforms, lairs and portals
# go. Opens a window (not --headless):
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_void_layout.gd -- <output folder> [name] [size]
#
# The camera looks straight down over (0, -75) with no fog; "size" is how many metres the picture is across (420 shows
# the walls, 760 the land round them). Every lair, portal and quarter mouth is printed as "MARK name x z" so a picture
# tool can label it. Your own save and settings are put aside and put back afterwards.

const SAVE := "user://save.json"
const BACKUP := "user://save.layout_capture_backup.json"
const SETTINGS := "user://settings.cfg"
const SETTINGS_BACKUP := "user://settings.layout_capture_backup.cfg"
const TOWN := "res://scenes/town/town.tscn"
const MIDDLE := Vector2(0, -75)

var out_dir := "user://layout_shots"
var file := "void_layout"
var size := 420.0


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		file = args[1]
	if args.size() > 2:
		size = float(args[2])
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1200, 1200))
	create_timer(600.0, true, false, true).timeout.connect(_finish)
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	if FileAccess.file_exists(SETTINGS) and not FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS, SETTINGS_BACKUP)
	var game := root.get_node("Game")
	var clock := root.get_node("Clock")
	game._resume = {}
	game.pending_message = ""
	game.hold_saves = true
	root.get_node("Settings").tips = false
	clock.pulls_home = false
	clock.on_earth = false
	clock.set_time(3, 12 * 60.0, true)
	change_scene_to_file(TOWN)
	for i in 40:
		await process_frame
	var player := current_scene.find_child("Player", true, false) as Node3D
	if player:
		var hud := player.get_node_or_null("HUD") as CanvasLayer
		if hud:
			hud.visible = false
		# Out of the way, so nothing streams in round her
		player.global_position = Vector3(0, 2, -60)
	for we in current_scene.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env:
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size
	cam.far = 3000
	current_scene.add_child(cam)
	cam.global_position = Vector3(MIDDLE.x, 600, MIDDLE.y)
	cam.rotation = Vector3(-PI / 2, 0, 0)
	cam.make_current()
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file + ".png"))
	print("SHOT ", file, " size ", size, " middle ", MIDDLE)
	_marks()
	_finish()


func _marks() -> void:
	var portals := root.get_node("Portals")
	for w in portals.WORLDS:
		print("MARK portal:%s %s %s" % [w.id, w.at.x, w.at.y])
	var bosses := root.get_node("Bosses")
	for id in bosses.LAIRS:
		var l: Dictionary = bosses.LAIRS[id]
		if l.has("at"):
			print("MARK lair:%s %s %s" % [id, l.at.x, l.at.y])
	print("MARK lair:gloop_gate %s %s" % [bosses.GATE.x, bosses.GATE.y])
	print("MARK lair:clockyard %s %s" % [bosses.CLOCKYARD.x, bosses.CLOCKYARD.y])
	print("MARK lair:boulder_hollow %s %s" % [bosses.HOLLOW.x, bosses.HOLLOW.y])
	print("MARK lair:skyreach %s %s" % [bosses.SKYREACH.x, bosses.SKYREACH.y])
	var arena := root.get_node("Arena")
	print("MARK lair:star_arena %s %s" % [arena.GATE.x, arena.GATE.y])
	var qs := load("res://scripts/quarter_stream.gd")
	for id in qs.STREAMS:
		var m: Vector2 = qs.mouth_of(id)
		print("MARK quarter:%s %s %s" % [id, m.x, m.y])


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SAVE)
		DirAccess.remove_absolute(BACKUP)
	else:
		DirAccess.remove_absolute(SAVE)
	if FileAccess.file_exists(SETTINGS_BACKUP):
		DirAccess.copy_absolute(SETTINGS_BACKUP, SETTINGS)
		DirAccess.remove_absolute(SETTINGS_BACKUP)
	quit()
