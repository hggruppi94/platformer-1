extends SceneTree

# The hero's sliders pushed to their limits (Dec 3 2026, Hayden: "show me a bunch of random characters that test the
# slider limits"). 28 heroes on hero_base: four fixed ones (every slider at its minimum, a boy; every slider at its
# maximum, a girl; a girl with everything else at its minimum; a boy with everything else at its maximum), then 24
# random ones from a fixed seed, so any of them can be drawn again: each slider is at its minimum or maximum, or now
# and then somewhere in between, with a random hairstyle, face picks, skin, hair and clothes colours.
# On a plain bright backdrop: lineups of seven (so the sizes compare), each one alone, a face close-up of each, and
# frames of four extreme ones running and jumping (tools/hero_limits_sheets.py makes the sheets and the GIF).
# Opens a window (not --headless). Touches no save:
#
#   godot --path "Godot Project/my-world" --script res://tools/capture_hero_limits.gd -- <output folder> [seed]
#
# Writes lineup_<n>.png, full_<nn>.png, face_<nn>.png, run/<frame>.png and heroes.txt (every hero's slider values).

const MODEL := "res://models/characters/hero_base.glb"
const SEED := 20261203
const RANDOM := 24
const PER_ROW := 7
const GAP := 0.8

var out_dir := "user://hero_limits"
var seed_no := SEED
var cam: Camera3D
var heroes: Array = []          # [label, hero]
var holders: Array = []         # one Node3D per hero, its body under it


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		seed_no = int(args[1])
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("run"))
	DisplayServer.window_set_size(Vector2i(1400, 900))
	_run.call_deferred()


# --- the heroes ---------------------------------------------------------------------------------------------------

func _all(at_max: bool, girl: bool) -> Dictionary:
	# Every slider at one end; the girl-boy slider set on its own
	var h := Hero.blank(girl)
	for k in Hero.SHAPE:
		h.shape[k] = Hero.SHAPE[k][1 if at_max else 0]
	h.shape["girl"] = 1.0 if girl else 0.0
	for k in Hero.FACE_SLIDERS:
		h.face[k] = Hero.FACE_SLIDERS[k][1 if at_max else 0]
	for s in ["height", "head"]:
		h[s] = Hero.SIZES[s][1 if at_max else 0]
	h.colors = {"hair": 5, "fur": 22}
	return h


func _end(lo: float, hi: float) -> float:
	# Mostly one end or the other, sometimes in between
	var r := randf()
	if r < 0.42:
		return lo
	if r < 0.84:
		return hi
	return snappedf(randf_range(lo, hi), 0.05)


func _random() -> Dictionary:
	var h := Hero.blank(randf() < 0.5)
	for k in Hero.SHAPE:
		h.shape[k] = _end(Hero.SHAPE[k][0], Hero.SHAPE[k][1])
	for k in Hero.FACE_SLIDERS:
		h.face[k] = _end(Hero.FACE_SLIDERS[k][0], Hero.FACE_SLIDERS[k][1])
	for s in ["height", "head"]:
		h[s] = _end(Hero.SIZES[s][0], Hero.SIZES[s][1])
	var styles: Array = Hairstyles.GIRL_STYLES + Hairstyles.BOY_STYLES
	h.hairstyle = styles[randi() % styles.size()]
	h.colors = {"fur": Hero.SKIN_TONES[randi() % Hero.SKIN_TONES.size()]}
	for part in ["hair", "eyes", "top", "bottoms", "shoes", "blush", "brows"]:
		h.colors[part] = 1 + randi() % Hero.SWATCHES.size()
	h.face["eye_style"] = Hero.EYE_STYLES.keys()[randi() % Hero.EYE_STYLES.size()]
	h.face["mouth"] = Hero.MOUTHS.keys()[randi() % Hero.MOUTHS.size()]
	h.face["teeth"] = Hero.TEETH.keys()[randi() % Hero.TEETH.size()]
	h.face["lashes"] = Hero.LASHES.keys()[randi() % Hero.LASHES.size()]
	h.face["marks"] = Hero.MARKS.keys().filter(func(_m: String) -> bool: return randf() < 0.35)
	return h


func _describe(n: int, label: String, h: Dictionary) -> String:
	var parts := ["#%02d %s" % [n, label]]
	var vals := []
	for k in Hero.SHAPE:
		vals.append("%s %s" % [k, Hero.shape_of(h, k)])
	for s in ["height", "head"]:
		vals.append("%s %s" % [s, h[s]])
	for k in Hero.FACE_SLIDERS:
		vals.append("%s %s" % [k, Hero.face_of(h, k)])
	parts.append("  body: " + ", ".join(vals.slice(0, Hero.SHAPE.size() + 2)))
	parts.append("  face: " + ", ".join(vals.slice(Hero.SHAPE.size() + 2)))
	parts.append("  picks: hair %s (%s), eyes %s, mouth %s, teeth %s, lashes %s, marks %s, colours %s" % [h.hairstyle,
		Hero.MODEL_HAIR.get(int(h.hairstyle), "?"), h.face.eye_style, h.face.mouth, h.face.teeth, h.face.lashes,
		str(h.face.marks), str(h.colors)])
	return "\n".join(parts)


# --- the studio -----------------------------------------------------------------------------------------------------

func _studio() -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.93, 0.94, 0.97)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.87, 0.92)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.rotation_degrees = Vector3(-40, 28, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(30, 30)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.86, 0.87, 0.9)
	floor_mesh.material_override = fm
	world.add_child(floor_mesh)
	cam = Camera3D.new()
	cam.fov = 30
	world.add_child(cam)
	cam.current = true
	return world


func _pose(body: Node3D, clip: String, t: float) -> void:
	var anim: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
	if anim and anim.has_animation(clip):
		if anim.current_animation != clip:
			anim.play(clip)
		anim.seek(t, true)
		anim.pause()


func _head(i: int) -> Vector3:
	# Where this hero's head bone is now (it moves with the head size, height and legs)
	var skel := Clothes._skeleton(holders[i].get_child(0))
	var b := skel.find_bone("head")
	return skel.global_transform * skel.get_bone_global_pose(b).origin


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _save(file: String, region := Rect2i()) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if region.size != Vector2i.ZERO:
		img = img.get_region(region)
	img.save_png(out_dir.path_join(file))
	print("SHOT ", file)


func _only(keep: Array) -> void:
	for i in holders.size():
		holders[i].visible = i in keep


func _run() -> void:
	seed(seed_no)
	heroes = [
		["every slider at its minimum (a boy)", _all(false, false)],
		["every slider at its maximum (a girl)", _all(true, true)],
		["a girl, everything else at its minimum", _all(false, true)],
		["a boy, everything else at its maximum", _all(true, false)],
	]
	for i in RANDOM:
		heroes.append(["random", _random()])
	heroes[2][1].hairstyle = 15        # (the fixed ones: long straight hair on the small girl, a quiff on the big boy,
	heroes[3][1].hairstyle = 26        #  the defaults on the other two)
	var text := ["hero_base slider limits, seed %d (tools/capture_hero_limits.gd)" % seed_no, ""]
	for n in heroes.size():
		text.append(_describe(n + 1, heroes[n][0], heroes[n][1]))
	var f := FileAccess.open(out_dir.path_join("heroes.txt"), FileAccess.WRITE)
	f.store_string("\n\n".join(text) + "\n")
	f.close()

	var world := _studio()
	var model: PackedScene = load(MODEL)
	for n in heroes.size():
		var holder := Node3D.new()
		world.add_child(holder)
		holder.position = Vector3((n % PER_ROW - (PER_ROW - 1) / 2.0) * GAP, 0, 0)
		var body: Node3D = model.instantiate()
		holder.add_child(body)
		Hero._apply_sliders(body, heroes[n][1], {})
		_pose(body, "idle", 0.3)
		holders.append(holder)
	await _frames(6)

	# Lineups of seven, side by side on the same floor so the sizes compare
	for row in ceili(heroes.size() / float(PER_ROW)):
		_only(range(row * PER_ROW, mini((row + 1) * PER_ROW, heroes.size())))
		cam.fov = 30
		cam.look_at_from_position(Vector3(0, 0.95, 11.0), Vector3(0, 0.62, 0))
		await _frames(8)
		await _save("lineup_%d.png" % (row + 1))

	# Each alone, full height, and its face close up
	for n in heroes.size():
		_only([n])
		# framed to their own height (the top of the head is about 0.3 m over the head bone at size 1)
		var x: float = holders[n].position.x
		var head := _head(n)
		var size := float(heroes[n][1].head) * float(heroes[n][1].height)
		var top := head.y + 0.3 * size
		cam.fov = 30
		cam.look_at_from_position(Vector3(x + 0.18 * top, top * 0.62, top * 2.4), Vector3(x, top * 0.5, 0))
		await _frames(6)
		await _save("full_%02d.png" % (n + 1), Rect2i(400, 0, 600, 900))
		var aim := head + Vector3(0, 0.13 * size, 0)
		cam.fov = 30
		cam.look_at_from_position(aim + Vector3(0.15 * size, 0.03 * size, 1.15 * size), aim)
		await _frames(6)
		await _save("face_%02d.png" % (n + 1), Rect2i(250, 0, 900, 900))

	# Four extreme ones running, then jumping, frame by frame (so every frame is drawn at the same pose times)
	var pick := [0, 1, 2, 3]
	_only(pick)
	for j in pick.size():
		holders[pick[j]].position = Vector3((j - 1.5) * 1.0, 0, 0)
	cam.fov = 30
	var frame := 0
	for clip in ["run", "jump", "fall", "land"]:
		var anim: AnimationPlayer = holders[0].get_child(0).find_child("AnimationPlayer", true, false)
		if not anim.has_animation(clip):
			continue
		var length := anim.get_animation(clip).length
		var count := 24 if clip == "run" else maxi(4, roundi(length * 15.0))
		var span := length * (2.0 if clip == "run" else 1.0)
		for k in count:
			var t := fmod(span * k / count, length) if clip == "run" else length * k / count
			for j in pick:
				_pose(holders[j].get_child(0), clip, t)
			cam.look_at_from_position(Vector3(0.9, 1.05, 6.0), Vector3(0, 0.62, 0))
			await _frames(2)
			await _save("run/%03d.png" % frame, Rect2i(100, 100, 1200, 700))
			frame += 1
	print("DONE ", heroes.size(), " heroes, ", frame, " run frames")
	quit()
