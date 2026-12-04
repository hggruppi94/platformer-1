extends SceneTree

# Checks the player's own hero (scripts/hero.gd, scripts/creator.gd) and house (scripts/home_decor.gd): a new game
# needs the creator and starts at home, the creator changes the body, hairstyle, colours, size and name and won't
# close without a name, "Surprise me" keeps the name, the hero saves and loads, an old save from before heroes asks
# for one and keeps its outfit, turning the hero (mouse or stick) keeps the mouse and leaves the camera alone, the
# wardrobe opens the creator, there's one body (hero_base, since Dec 3 2026) shaped by sliders from girl to boy, its
# Face tab picks eyes, mouths, teeth, lashes and marks and slides their size and shape, its hairstyles are its own
# meshes (with the code-built ones for any not built yet), old heroes become hero_base, New Game while it's open
# starts cleanly (and asks again after a quit), dialogue says the player's name and pronouns, the house's Decorate spot changes the
# colours and furniture (and they save), and Nina is a friend in town with things to say.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/test_creator.gd
#
# Your own save is put aside and put back at the end.

const SAVE := "user://save.json"
const BACKUP := "user://save.test_backup.json"
const HOUSE := "res://scenes/interiors/my_house.tscn"
const EARTH := "res://scenes/earth/earth.tscn"
const TOWN := "res://scenes/town/town.tscn"

var failures := 0
var windowed := DisplayServer.get_name() != "headless"   # headless Godot can't grab the mouse, so mouse modes are only checked with a window
var game: Node
var creator: Node
var dialogue: Node


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT FAILED (timed out)")
		_finish())
	_run.call_deferred()


func _run() -> void:
	if FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(SAVE, BACKUP)
	game = root.get_node("Game")
	creator = root.get_node("Creator")
	dialogue = root.get_node("Dialogue")

	# --- A new game: no hero yet, wakes up at home on Earth ---
	game.hero = Hero.blank()
	game.needs_creator = true
	game.home = {}
	game._resume = {}
	game.next_spawn = "HomeSpawn"
	change_scene_to_file(EARTH)
	await _frames(6)
	check(game.START_SCENE == EARTH, "a game starts at home on Earth")
	var p := current_scene.find_child("Player", true, false) as Node3D
	check(p.get("rider") == "hero" and (p.get("model") as Node3D).name == "Hero", "the player is their own hero")

	# --- The creator ---
	creator.open(true)
	await _frames(2)
	check(creator.is_open() and p.get("input_locked"), "the creator opens, and the hero waits while it's open")
	creator.set_girl(true)
	creator.set_girl(false)
	await _frames(2)
	var model := p.get("model") as Node3D
	check(game.hero.body == "hero_base" and model.scene_file_path == Hero.BODIES.hero_base.model
		and is_zero_approx(Hero.shape_of(game.hero, "girl")), "the Boy button makes them a boy (hero_base, girl slider at 0)")
	creator.set_girl(true)
	await _frames(2)
	model = p.get("model") as Node3D
	check(game.hero.body == "hero_base" and is_equal_approx(Hero.shape_of(game.hero, "girl"), 1.0)
		and _blend(model, "hero_base", "girl") > 0.99, "...and Girl a girl, on the same body (its girl blend shape at 1)")
	creator.set_value("hairstyle", Hairstyles.GIRL_STYLES[0])
	await _frames(2)
	model = p.get("model") as Node3D
	var hair_shown := _shown_hair(model)
	check(hair_shown == [Hero.MODEL_HAIR[Hairstyles.GIRL_STYLES[0]]], "picking a hairstyle shows its own mesh on the model, and only that one")
	# A style not built on the model yet falls back to the code-built one (scripts/hair_kit.gd)
	var missing := -1
	for style in Hairstyles.GIRL_STYLES + Hairstyles.BOY_STYLES:
		if model.find_child(str(Hero.MODEL_HAIR.get(style, "-")), true, false) == null:
			missing = style
			break
	if missing >= 0:
		creator.set_value("hairstyle", missing)
		await _frames(2)
		model = p.get("model") as Node3D
		var kit := false
		for h in model.find_children("Clothes *", "BoneAttachment3D", true, false):
			if h.get_child_count() > 0 and h.get_child(0).name == "Hairstyle":
				kit = true
		check(kit and _shown_hair(model).is_empty(), "a style not built on the model yet (%s) is the code-built one" % Hairstyles.name_of(missing))
		creator.set_value("hairstyle", Hairstyles.GIRL_STYLES[0])
		await _frames(2)
		model = p.get("model") as Node3D
	creator.set_color("fur", 15)
	await _frames(2)
	var skin := Clothes._surfaces(Clothes._body(model), ["Skin"])
	var fur := Clothes._body(model).get_surface_override_material(skin[0]) as StandardMaterial3D
	check(fur != null and not fur.albedo_color.is_equal_approx(Color.WHITE), "a skin swatch recolours their skin")
	creator.set_value("height", 1.15)
	await _frames(2)
	check(is_equal_approx(model.scale.y, 1.15), "the height slider makes them taller")

	# --- hero_base's sliders: the Body tab's shape, the Face tab's face ---
	creator._tab = "Body"
	creator._fill()
	await _frames(1)
	for key in ["build", "legs", "girl"]:
		check(creator._content.find_child("Slider shape " + key, true, false) != null, "the Body tab has a %s slider" % key)
	game.hero.shape["legs"] = 1.15
	game.hero.shape["build"] = 0.8
	game.equipment_changed.emit()
	await _frames(2)
	model = p.get("model") as Node3D
	var shape := Clothes._skeleton(model).get_node_or_null("BodyShape") as BodyShape
	check(shape != null and is_equal_approx(shape.legs, 1.15) and float(model.get_meta("leg_lift", 0.0)) > 0.05,
		"the Legs slider makes the legs longer and lifts the hips to match")
	check(_blend(model, "hero_base", "build") > 0.79, "the Build slider sets the body's build blend shape")
	creator._tab = "Face"
	creator._fill()
	await _frames(1)
	for key in ["eye_size", "eye_lids", "eye_spacing", "smile", "brow_raise", "brow_thick"]:
		check(creator._content.find_child("Slider face " + key, true, false) != null, "the Face tab has a %s slider" % key)
	for key in ["cheeks", "jaw", "nose", "chin"]:
		check(creator._content.find_child("Slider shape " + key, true, false) != null, "...and a %s slider" % key)
	check(creator._content.find_child("Pick teeth", true, false) != null and creator._content.find_child("Pick lashes", true, false) != null
		and creator._content.find_child("Marks", true, false) != null, "...and picks for teeth, lashes and marks")
	game.hero.face["eye_size"] = 1.0
	game.hero.shape["nose"] = -1.0
	creator._set_face("eye_style", "star")
	creator._set_face("mouth", "grin")
	creator._set_face("teeth", "gap")
	creator._toggle_mark("freckles")
	await _frames(2)
	model = p.get("model") as Node3D
	check(_visible(model, "Eyes Star") and not _visible(model, "Eyes Plain"), "the eye picker swaps the eyes")
	check(_blend(model, "Eyes Star", "eye_size") > 0.99, "...and the eye size slider grows them (a blend shape on the eyes)")
	check(_blend(model, "hero_base", "nose") < -0.99 and _blend(model, "Brows", "nose") < -0.99,
		"the nose slider shapes the face, and the face parts follow it")
	check(_visible(model, "Mouth Grin") and _visible(model, "Teeth Gap") and not _visible(model, "Mouth Smile")
		and not _visible(model, "Teeth"), "a grin shows the teeth picked")
	check(_visible(model, "Freckles") and not _visible(model, "Plaster"), "a mark shows when it's picked, and only then")
	creator._toggle_mark("freckles")
	creator._set_face("eye_style", "plain")
	creator._set_face("mouth", "smile")
	await _frames(2)
	check(not _visible(p.get("model"), "Freckles") and not _visible(p.get("model"), "Teeth Gap"), "...and goes again")
	var alien := Hero.BODIES.alien.face as Dictionary
	check(not FaceSculpt.has_feature(alien, "ears") and FaceSculpt.has_feature(alien, "eyes"), "a body with no ears has no ears slider")

	# --- One body: hero_base, a girl or a boy, with their own ten hairstyles ---
	check(Hero.choices(game.hero) == ["hero_base"], "the creator offers one body, hero_base")
	creator._tab = "Body"
	creator._fill()
	check(creator._content.find_child("Pick girl", true, false) is Button and creator._content.find_child("Pick boy", true, false) is Button,
		"...with Girl and Boy as two big buttons on the Body tab")
	var tones: Node = creator._content.find_child("Swatches fur", true, false)
	check(tones != null and tones.get_child_count() == Hero.SKIN_TONES.size() + 1, "...with skin tones to pick from")
	creator._tab = "Hair"
	creator._fill()
	var grid: Node = creator._content.find_child("Hair styles", true, false)
	check(grid != null and grid.get_child_count() == 10, "the Hair tab shows the girls' ten styles")
	creator.set_girl(false)
	await _frames(2)
	check(int(game.hero.hairstyle) in Hairstyles.BOY_STYLES, "...and a boy gets a boy's style")
	grid = creator._content.find_child("Hair styles", true, false)
	check(grid.get_child_count() == 10 and (grid.get_child(0) as Button).text == "Hero spikes", "...and the boys' ten")
	creator._all_hair = true
	creator._fill()
	check(creator._content.find_child("Hair styles", true, false).get_child_count() == 20, "Show every style shows all twenty")
	creator._all_hair = false
	for style in Hairstyles.GIRL_STYLES + Hairstyles.BOY_STYLES:
		var built := Hairstyles.build(style, Color(0.4, 0.25, 0.1))
		var ok := built != null and built.get_child_count() > 0 and HairKit.ABOUT.has(Hairstyles.name_of(style))
		check(ok, "the %s hairstyle can still be code-built (the fallback)" % Hairstyles.name_of(style))
		if built:
			built.free()
	# Old heroes become hero_base
	var old := Hero.migrate({"name": "Pip", "pronouns": "they", "body": "moth", "hairstyle": 3, "colors": {"fur": 16, "hair": 5}})
	check(old.body == "hero_base" and Hero.is_girl(old) and old.hairstyle == Hairstyles.GIRL_STYLES[0] and not old.colors.has("fur")
		and old.colors.hair == 5, "an old moth hero becomes a girl with a ponytail, their skin their own and their hair colour kept")
	old = Hero.migrate({"name": "Max", "pronouns": "he", "body": "hippo", "hairstyle": 7, "colors": {"fur": 3}})
	check(old.body == "hero_base" and not Hero.is_girl(old) and old.hairstyle == 27 and old.colors.fur == 3,
		"an old he/him hippo becomes a boy (mohawk to faux-hawk, skin tone kept)")
	old = Hero.migrate({"body": "human_boy", "pronouns": "they", "hairstyle": 22, "colors": {"fur": 22, "hair": 6}, "build": 1.3})
	check(old.body == "hero_base" and is_zero_approx(Hero.shape_of(old, "girl")) and old.hairstyle == 22 and old.colors.fur == 22
		and old.colors.hair == 6 and is_equal_approx(Hero.shape_of(old, "build"), 1.0) and is_equal_approx(float(old.build), 1.0),
		"a human boy becomes hero_base with the girl slider at 0, keeping his style, skin and hair (his build on the slider)")
	old = Hero.migrate({"body": "human_girl", "pronouns": "she", "hairstyle": 17})
	check(old.body == "hero_base" and is_equal_approx(Hero.shape_of(old, "girl"), 1.0) and old.hairstyle == 17,
		"...and a human girl with the girl slider at 1")
	check(Hero.migrate(old) == old, "...and migrating again changes nothing")
	game.hero["body"] = "human_boy"
	creator.step_body(0)
	await _frames(2)
	game.hero["name"] = ""
	creator.close()
	check(creator.is_open() and creator._tab == "Name", "it won't close without a name, and goes to the Name tab")
	game.hero["name"] = "Luna"
	creator.set_value("pronouns", "she")
	creator.surprise()
	check(game.hero.name == "Luna" and game.hero.pronouns == "she", "Surprise me keeps their name and pronouns")
	creator.close()
	await _frames(2)
	check(not creator.is_open() and not game.needs_creator and not p.get("input_locked"), "Done closes it and they can move")

	# --- Their name in dialogue ---
	check(dialogue._fill("Hi, {player}! {They} said {their} name.") == "Hi, Luna! She said her name.",
		"dialogue says their name and pronouns")

	# --- Saving and loading ---
	var made: Dictionary = game.hero.duplicate(true)
	game.save_game()
	game.hero = Hero.blank()
	game.load_game()
	check(game.hero.name == "Luna" and game.hero.body == made.body and not game.needs_creator, "the hero saves and loads")
	# An old save, from before heroes: Nina's outfit becomes theirs, and they get to make a hero
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	data.erase("hero")
	data["outfits"] = {"nina": {"face": "star_glasses"}}
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	game.load_game()
	check(game.needs_creator and game.outfits.get("hero", {}).get("face") == "star_glasses", "an old save asks for a hero and keeps its outfit")
	game.hero = made
	game.needs_creator = false

	# --- Decorating the house ---
	change_scene_to_file(HOUSE)
	await _frames(6)
	var shop := root.get_node("Shop")
	shop.open("Decorate")
	game.home = {}
	shop.decorate("spot2", 1)
	shop.decorate("walls", 2)
	shop.close()
	await _frames(2)
	var spot := current_scene.get_node("Decor/spot2") as Node3D
	var shown := []
	for c in spot.get_children():
		if (c as Node3D).visible:
			shown.append(String(c.name))
	check(shown == ["Item toy_chest"], "the Decorate arrows change what's in a spot (%s)" % [shown])
	check(int(game.home.walls) == 2, "...and the wall colour")
	var walls := (current_scene as Node).get("_mats").get("walls") as StandardMaterial3D
	check(walls != null and walls.albedo_color.is_equal_approx(current_scene.COLORS.walls[2]), "...which the walls show")
	game.save_game()
	game.home = {}
	game.load_game()
	check(game.home.get("spot2") == "toy_chest" and int(game.home.walls) == 2, "the decorating saves")

	# --- Nina is a friend in town ---
	game.next_spawn = ""
	change_scene_to_file(TOWN)
	await _frames(6)
	var nina := current_scene.find_child("Nina", true, false) as Node3D
	check(nina != null and nina.get_node("Talk").get("character_id") == "nina", "Nina lives in town now, and can be talked to")
	var first: Array = dialogue.pick_conversation("nina")
	check(first.size() > 0, "...with things to say")
	check(current_scene.find_child("My House", true, false) != null, "the town has My House, apart from Nina's")

	# --- Turning the hero keeps the mouse (it used to vanish: a click in the world grabbed it for the camera) ---
	var pause := root.get_node("PauseMenu")
	p = current_scene.find_child("Player", true, false) as Node3D
	var visual := p.get_node("Visual") as Node3D
	var arm := p.find_child("SpringArm3D", true, false) as Node3D
	creator.open()
	await _frames(2)
	check(not windowed or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the creator shows the mouse")
	var probe := ClickProbe.new()
	current_scene.add_child(probe)
	var yaw := visual.rotation.y
	var arm_yaw := arm.rotation.y
	var at := Vector2(root.get_visible_rect().size.x * 0.75, root.get_visible_rect().size.y * 0.5)
	_mouse_button(at, true)
	for i in 5:
		var move := InputEventMouseMotion.new()
		move.position = at + Vector2(20 * (i + 1), 0)
		move.relative = Vector2(20, 0)
		root.push_input(move)
	_mouse_button(at + Vector2(100, 0), false)
	await _frames(2)
	check(not is_equal_approx(visual.rotation.y, yaw), "dragging the mouse turns the hero round")
	check(probe.clicks == 0, "...and the drag's clicks don't reach the game camera, which would grab the mouse")
	check(not windowed or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "...and the mouse stays visible after turning them")
	probe.queue_free()
	check(is_equal_approx(arm.rotation.y, arm_yaw), "...and the game camera behind doesn't turn")
	# The controller's right stick turns them too, and not the camera
	yaw = visual.rotation.y
	Input.action_press("look_right")
	await _frames(5)
	Input.action_release("look_right")
	check(visual.rotation.y > yaw + 0.01 and is_equal_approx(arm.rotation.y, arm_yaw), "the right stick turns the hero, not the camera")
	# Pausing and resuming gives the mouse back to the creator
	pause.open()
	pause.close()
	check(creator.is_open() and (not windowed or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE), "resuming from the pause menu keeps the creator's mouse")
	var player_cam := arm.get_node("Camera3D") as Camera3D
	creator.close()
	await _frames(2)
	check(not creator.is_open() and player_cam.current and (not windowed or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED),
		"Done goes back to the game camera and grabs the mouse again")

	# --- The wardrobe opens the creator ---
	var shop2 := root.get_node("Shop")
	shop2.open("Wardrobe")
	await _frames(2)
	var remake := shop2._rows.find_child("Button remake", true, false) as Button
	check(remake != null, "the wardrobe has a button to change your hero")
	if remake:
		remake.pressed.emit()
		await _frames(2)
		check(creator.is_open() and not shop2.is_open() and not paused, "...which closes the wardrobe and opens the creator")
		creator.close()
		await _frames(2)
		# (The first landing's swirl, scripts/first_night.gd, may still be holding them still: let it finish)
		var fn := root.get_node("FirstNight")
		for i in 600:
			if not fn.is_arriving():
				break
			await process_frame
		check(not creator.is_open() and player_cam.current and not p.get("input_locked"),
			"...and Done goes back to the game (held by: %s)" % [p.call("input_locks")])

	# --- New Game from the pause menu while making a hero ---
	creator.open()
	await _frames(2)
	pause.open()
	pause.close()
	game.new_game()
	await _frames(8)
	check(not creator.is_open(), "a new game puts away the creator that was open in the old scene")
	check(game.needs_creator and str(game.hero.get("name", "")) == "", "...and starts with no hero yet")
	var p2 := current_scene.find_child("Player", true, false) as Node3D
	check(p2 != null and p2 != p and current_scene.scene_file_path == EARTH, "...at home on Earth, with a new player")
	creator.open(true)
	await _frames(2)
	check(creator.is_open() and p2.get("input_locked") and creator._cam != null and creator._cam.current,
		"...where the creator opens again for the new hero")
	check((not windowed or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE) and creator._tab == "Body", "...with the mouse, on the Body tab")
	# Quitting before the hero's made (the new game has already saved) asks for one again next time
	game.save_game()
	game.load_game()
	check(game.needs_creator, "a new game saved before the hero's made still opens the creator next time")
	game._resume = {}
	game.hero["name"] = "Luna"
	creator.close()
	await _frames(2)
	check(not creator.is_open() and not p2.get("input_locked") and (not windowed or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED),
		"Done after a new game lets the hero move")
	game.load_game()
	check(not game.needs_creator and game.hero.name == "Luna", "...and once it's made, loading doesn't ask again")
	game._resume = {}
	_end()


func _head_width(mesh: Mesh) -> float:
	# How wide their head is, ears and all (everything above the neck)
	var w := 0.0
	for i in mesh.get_surface_count():
		for v in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if v.y > 1.0:
				w = maxf(w, absf(v.x))
	return w * 2.0


func _part_box(mesh: Mesh, surface: int) -> AABB:
	var v: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var box := AABB(v[0], Vector3.ZERO)
	for x in v:
		box = box.expand(x)
	return box


class ClickProbe extends Node:
	# Counts mouse clicks that get past the creator to the game (where the camera would grab the mouse)
	var clicks := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			clicks += 1


func _mouse_button(at: Vector2, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	click.position = at
	root.push_input(click)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _end() -> void:
	print("RESULT %s (%d failed)" % ["OK" if failures == 0 else "FAILED", failures])
	_finish()


func _finish() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.rename_absolute(BACKUP, SAVE)
	quit(1 if failures > 0 else 0)


func _blend(model: Node, mesh_name: String, key: String) -> float:
	# A blend shape's value on one of hero_base's meshes (0 if it hasn't got that mesh or shape)
	var mi := model.find_child(mesh_name, true, false) as MeshInstance3D
	if mi == null:
		return 0.0
	var i := mi.find_blend_shape_by_name(StringName(key))
	return mi.get_blend_shape_value(i) if i >= 0 else 0.0


func _visible(model: Node, mesh_name: String) -> bool:
	var mi := model.find_child(mesh_name, true, false) as MeshInstance3D
	return mi != null and mi.visible


func _shown_hair(model: Node) -> Array:
	# The "Hair <Style>" meshes showing on hero_base
	var out := []
	for n in Hero.MODEL_HAIR.values():
		if _visible(model, str(n)):
			out.append(str(n))
	return out
