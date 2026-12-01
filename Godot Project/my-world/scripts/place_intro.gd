extends CanvasLayer

# A little "here's where you are" cutscene for the first time the player arrives somewhere (Hayden's 11 Nov 2026
# playtest: the job board's tutorial "carries over into the Void with a cutscene showing the location when you enter
# for the first time"). Black bars slide in and a camera of its own glides through a list of shots, each with a
# caption, then hands back to the player's camera. The player's camera and spring arm are left as they were.
# Jump, Interact or Accept skips it. While it plays the player's controls are held (`place_intro`), the HUD steps away
# and the minimap waits (group "cutscene_playing", scripts/map_screen.gd).
#
# A shot is {"from": Vector3, "look": Vector3, "time": seconds, "title": "", "caption": ""}: the camera moves from the
# last shot's spot to this one's over its time, easing, looking from the last target to this one. A shot can also have
# "start" (and "start_look"): the camera cuts there first and glides on from it (the opening's first shot, scripts/
# opening.gd), "sound": a sound played as the shot begins (the knock at the door), "shake": a camera shake as it
# begins (scripts/juice.gd), and "call": a Callable called as it begins (a crack splitting open on cue, scripts/
# crack_opening.gd).
#
# The film keys (the bosses' intros, scripts/boss_hud.gd; any cutscene can use them). Read first: devkine/Epic-Camera-X
# (MIT: a lens pass with vignette, chromatic aberration, grain and grading, and depth of field through the camera's
# attributes), anna-claudette/godot-cinematic-camera (MIT: lens profiles like close-up, low hero and telephoto, rail
# moves, hand-held trauma), ramokz/phantom-camera (MIT: Cinemachine-style framing and tween eases), and
# TheAenema/The-Run-Cinematic-Project (CC BY 4.0: an animated camera with a hand-held one on top, flares). We took the
# ideas, not the addons: each needs a plugin or an autoload switched on, and this is a few dozen lines on our own player.
#   "fov": the lens this shot eases to (60 is the player's; 30 is a long lens, 80 a wide one),
#   "roll": a tilted ("dutch") angle in degrees, "ease": smooth (the default), in, out, snap (fast, then settles),
#   "orbit": degrees to swing round the shot's look point (from where the last shot ended; "from" only sets the height
#   and distance it eases to), "handheld": how much a hand-held camera sways (0 off; never with Reduce motion),
#   "dof": blur what's well behind the look point (and close in front), "flash": a Color the screen flashes as it
#   begins (soft with Reduce flashing), "plate": {"colour", "trim"} shows the title as a name plate in the lower
#   third: big letters in the trim colour, a line that draws out either side, the caption under it.
# play(list, look) also takes a look for the whole cutscene: {"film": true} (the lens pass over the picture),
# "tint" (a Color the picture's graded towards), "exposure" (brighter or darker: a bright snowy place goes down).
#
# No class_name on purpose
# (preload it), so --script tools can load it before the autoloads exist.

signal done

const BAR := 0.11
const SKIP_ACTIONS := ["jump", "interact", "ui_accept"]
# A skip only counts this long into the first shot. It was 0.3 s, so a jump while walking out of the door skipped
# the shot of Nina half a second in, and all that showed was a jolt of Nina and Bruno staring at the camera (Hayden,
# 14 Nov 2026: "theres a weird screen pause with nina and bruno staring at you for a half second").
const SKIP_AFTER := 1.2

var shots: Array = []
var cam: Camera3D
var _old_cam: Camera3D
var _t := 0.0
var _i := 0
var _from := Vector3.ZERO
var _look_from := Vector3.ZERO
var _playing := false
var _title: Label
var _caption: Label
var _skip: Label
var _hidden: Array = []
var _at := Vector3.ZERO          # where the camera is this frame (before the hand-held sway), so a shot carries on from it
var _look := Vector3.ZERO
var _fov_from := 60.0
var _roll_from := 0.0
var _roll := 0.0
var _bars: Array = []
var _film: ColorRect
var _flash: ColorRect
var _plate: Control
var _plate_line: ColorRect
var _plate_name: Label
var _plate_words: Label
var _look_opts := {}

const FILM_SHADER := """
shader_type canvas_item;
// The lens pass for a cutscene (after devkine/Epic-Camera-X, MIT): colours split a little towards the edges like a
// real lens, a soft vignette, a fine moving grain, and a gentle grade towards a tint.
uniform sampler2D screen: hint_screen_texture, filter_linear;
uniform float aberration = 0.0035;
uniform float vignette = 0.55;
uniform float grain = 0.045;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_amount = 0.12;
uniform float contrast = 1.08;
uniform float strength = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - 0.5;
	float r2 = dot(d, d);
	vec2 off = d * aberration * strength * (0.4 + r2 * 4.0);
	vec3 c = vec3(texture(screen, uv + off).r, texture(screen, uv).g, texture(screen, uv - off).b);
	c = (c - 0.5) * mix(1.0, contrast, strength) + 0.5;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, l * tint.rgb * 1.15 + c * 0.25, tint_amount * strength);
	c *= mix(1.0, smoothstep(0.85, 0.18, r2 * 1.6), vignette * strength);
	c += (hash(uv * 900.0 + vec2(TIME * 13.1, TIME * 7.7)) - 0.5) * grain * strength;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
"""


func _ready() -> void:
	layer = 4
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_film = ColorRect.new()
	_film.name = "Film"
	_film.set_anchors_preset(Control.PRESET_FULL_RECT)
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = FILM_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_film.material = mat
	_film.visible = false
	add_child(_film)
	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)
	_bars = [_bar(true), _bar(false)]
	_make_plate()
	_title = _label(60, Color(1.0, 0.85, 0.3))
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_top = 110
	_caption = _label(32, Color(1.0, 0.97, 0.85))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.offset_bottom = -110
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.custom_minimum_size.x = 1000
	_skip = _label(20, Color(0.85, 0.85, 0.95))
	_skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_right = -24
	_skip.offset_bottom = -16
	for l in [_title, _caption]:
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.grow_vertical = Control.GROW_DIRECTION_BOTH
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	visible = false


func playing() -> bool:
	return _playing


func length() -> float:
	var total := 0.0
	for s in shots:
		total += float(s.get("time", 2.0))
	return total


func play(list: Array, look := {}) -> void:
	# Starts at the player's camera, so the first shot glides away from where they're looking
	shots = list
	_look_opts = look
	if shots.is_empty():
		done.emit()
		return
	var scene := get_tree().current_scene
	_old_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.name = "Place Intro Camera"
	cam.fov = _old_cam.fov if _old_cam else 60.0
	cam.far = 1500.0
	if look.has("exposure") or _any_dof():
		var at := CameraAttributesPractical.new()
		at.exposure_multiplier = float(look.get("exposure", 1.0))
		cam.attributes = at
	scene.add_child(cam)
	if _old_cam:
		_from = _old_cam.global_position
		_look_from = _old_cam.global_position - _old_cam.global_basis.z * 10.0
	else:
		_from = shots[0].from
		_look_from = shots[0].look
	_t = 0.0
	_i = 0
	_fov_from = cam.fov
	_roll_from = 0.0
	_roll = 0.0
	_at = _from
	_look = _look_from
	_cut_in()
	cam.global_position = _from
	cam.make_current()
	_film.visible = bool(look.get("film", false))
	if _film.visible:
		var m := _film.material as ShaderMaterial
		m.set_shader_parameter("tint", look.get("tint", Color(1, 1, 1)))
		m.set_shader_parameter("tint_amount", 0.14 if look.has("tint") else 0.0)
		m.set_shader_parameter("strength", 0.0)
		create_tween().tween_method(func(v: float) -> void: m.set_shader_parameter("strength", v), 0.0, 1.0, 0.5)
	for b in _bars:
		(b as Control).scale.y = 0.0
		create_tween().tween_property(b, "scale:y", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_playing = true
	visible = true
	add_to_group("cutscene_playing")
	Game.hold_controls(&"place_intro", true)
	_skip.text = "%s to skip" % Settings.prompt("jump")
	_hide_hud()
	_show_words()


func stop() -> void:
	if not _playing:
		return
	_playing = false
	visible = false
	_film.visible = false
	_flash.color.a = 0.0
	_plate.visible = false
	remove_from_group("cutscene_playing")
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	if is_instance_valid(cam):
		cam.queue_free()
	if is_instance_valid(_old_cam):
		_old_cam.make_current()
	cam = null
	Game.hold_controls(&"place_intro", false)
	done.emit()


func _process(delta: float) -> void:
	if not _playing:
		return
	if not is_instance_valid(cam):
		stop()
		return
	# A hitch (a place still loading its shaders) counts as a tenth of a second at most, so it never skips a shot
	_t += minf(delta, 0.1)
	for a in SKIP_ACTIONS:
		if InputMap.has_action(a) and Input.is_action_just_pressed(a) and (_t > SKIP_AFTER or _i > 0):
			stop()
			return
	var shot: Dictionary = shots[_i]
	var time := float(shot.get("time", 2.0))
	var k := _eased(str(shot.get("ease", "smooth")), clampf(_t / time, 0.0, 1.0))
	var look := _look_from.lerp(shot.look, k)
	var at := _from.lerp(shot.from, k)
	if shot.has("orbit"):
		# Swing round the look point, easing to the shot's own height and distance as it goes
		var pivot: Vector3 = shot.look
		var flat := (_from - pivot) * Vector3(1, 0, 1)
		var want := (Vector3(shot.from) - pivot) * Vector3(1, 0, 1)
		var dist := lerpf(flat.length(), want.length(), k)
		var dir := flat.normalized().rotated(Vector3.UP, deg_to_rad(float(shot.orbit)) * k) if flat.length() > 0.01 \
			else Vector3.BACK
		at = pivot + dir * dist + Vector3.UP * (lerpf(_from.y, Vector3(shot.from).y, k) - pivot.y)
	_at = at
	_look = look
	cam.fov = lerpf(_fov_from, float(shot.get("fov", _fov_from)), k)
	_roll = lerpf(_roll_from, deg_to_rad(float(shot.get("roll", 0.0))), k)
	var sway := float(shot.get("handheld", 0.0)) * (0.0 if Settings.reduce_motion else 1.0)
	var s := _t * 1.7 + _i * 3.1
	var wobble := Vector3(sin(s * 1.3) + 0.4 * sin(s * 3.7), sin(s * 1.1 + 1.0) + 0.3 * sin(s * 4.3), 0.0) * 0.06 * sway
	cam.global_position = at + cam.global_basis * wobble if cam.is_inside_tree() else at
	if at.distance_to(look) > 0.01:
		cam.look_at(look, Vector3.UP)
		cam.rotate_object_local(Vector3.BACK, _roll + sin(s * 0.9) * 0.012 * sway)
	_focus(shot, at.distance_to(look))
	if _t >= time:
		_t = 0.0
		_from = _at
		_look_from = _look
		_fov_from = cam.fov
		_roll_from = _roll
		_i += 1
		if _i >= shots.size():
			stop()
			return
		_cut_in()
		_show_words()


func _eased(kind: String, k: float) -> float:
	match kind:
		"linear":
			return k
		"in":
			return k * k * k
		"out":
			return 1.0 - pow(1.0 - k, 3.0)
		"snap":
			return 1.0 - pow(1.0 - k, 5.0)
	return smoothstep(0.0, 1.0, k)


func _any_dof() -> bool:
	return shots.any(func(sh: Dictionary) -> bool: return bool(sh.get("dof", false)))


func _focus(shot: Dictionary, dist: float) -> void:
	# Depth of field on the look point: what's well behind it (and right in front of the lens) goes soft
	var a := cam.attributes as CameraAttributesPractical
	if a == null:
		return
	var on := bool(shot.get("dof", false))
	a.dof_blur_far_enabled = on
	a.dof_blur_near_enabled = on
	if on:
		a.dof_blur_far_distance = dist * 1.6 + 2.0
		a.dof_blur_far_transition = dist * 1.2 + 4.0
		a.dof_blur_near_distance = maxf(dist * 0.35, 0.5)
		a.dof_blur_near_transition = 1.0
		a.dof_blur_amount = 0.08


func _cut_in() -> void:
	# A shot that starts somewhere of its own (a cut, not a glide from the last one), and its sound
	var shot: Dictionary = shots[_i]
	if shot.has("start"):
		_from = shot.start
		_look_from = shot.get("start_look", shot.look)
	if str(shot.get("sound", "")) != "":
		Audio.play(str(shot.sound), -2.0, 0.0)
	if float(shot.get("shake", 0.0)) > 0.0:
		Juice.shake(float(shot.shake))
		Juice.rumble(0.5 * float(shot.shake), 0.6, 0.3 * float(shot.shake))
	if shot.get("flash") is Color:
		var c: Color = shot.flash
		_flash.color = Color(c.r, c.g, c.b, 0.3 if Settings.reduce_flashing else 0.85)
		create_tween().tween_property(_flash, "color:a", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	var cue = shot.get("call")
	if cue is Callable and (cue as Callable).is_valid():
		(cue as Callable).call()


func _show_words() -> void:
	var shot: Dictionary = shots[_i]
	if shot.has("plate"):
		_show_plate(shot)
		return
	_plate.visible = false
	for pair in [[_title, str(shot.get("title", "")), 60], [_caption, Settings.fill(str(shot.get("caption", ""))), 32]]:
		var l: Label = pair[0]
		if str(pair[1]) == l.text:
			continue
		l.text = str(pair[1])
		l.add_theme_font_size_override("font_size", int(int(pair[2]) * Settings.text_scale))
		if l == _caption:
			UiStyle.bottom_caption(_caption)
		l.modulate.a = 0.0
		create_tween().tween_property(l, "modulate:a", 1.0, 0.4)
	if str(shot.get("caption", "")) != "":
		Audio.play("swish", -12.0, 0.1)


func _hide_hud() -> void:
	_hidden.clear()
	var p := get_tree().current_scene.find_child("Player", true, false)
	if p == null:
		return
	for c in p.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			_hidden.append(c)


func _make_plate() -> void:
	# The boss's name plate in the lower third: its name big in its trim colour, a line drawing out either side of it,
	# its few words small underneath
	_plate = Control.new()
	_plate.name = "Plate"
	_plate.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.visible = false
	add_child(_plate)
	_plate_line = ColorRect.new()
	_plate_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_line.anchor_left = 0.2
	_plate_line.anchor_right = 0.8
	_plate_line.anchor_top = 0.74
	_plate_line.anchor_bottom = 0.74
	_plate_line.offset_bottom = 3
	_plate.add_child(_plate_line)
	_plate_name = Label.new()
	_plate_words = Label.new()
	for pair in [[_plate_name, 0.74, true], [_plate_words, 0.745, false]]:
		var l: Label = pair[0]
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.anchor_left = 0.0
		l.anchor_right = 1.0
		l.anchor_top = pair[1]
		l.anchor_bottom = pair[1]
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN if pair[2] else Control.GROW_DIRECTION_END
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if pair[2] else VERTICAL_ALIGNMENT_TOP
		l.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.08))
		l.add_theme_constant_override("outline_size", 14 if pair[2] else 8)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		l.add_theme_constant_override("shadow_offset_y", 4)
		_plate.add_child(l)


func _show_plate(shot: Dictionary) -> void:
	var p: Dictionary = shot.plate
	var trim: Color = p.get("trim", Color(1.0, 0.85, 0.3))
	var colour: Color = p.get("colour", Color(1, 1, 1))
	_title.text = ""
	_caption.text = ""
	_plate.visible = true
	_plate_line.color = trim
	_plate_name.text = str(shot.get("title", "")).to_upper()
	_plate_words.text = Settings.fill(str(shot.get("caption", "")))
	var font := UiStyle.font()
	var big := FontVariation.new()
	if font:
		big.base_font = font
	big.spacing_glyph = 6
	_plate_name.add_theme_font_override("font", big)
	if font:
		_plate_words.add_theme_font_override("font", font)
	_plate_name.add_theme_font_size_override("font_size", int(64 * Settings.text_scale))
	_plate_words.add_theme_font_size_override("font_size", int(28 * Settings.text_scale))
	_plate_name.add_theme_color_override("font_color", trim.lerp(Color.WHITE, 0.2))
	_plate_words.add_theme_color_override("font_color", colour.lerp(Color.WHITE, 0.45))
	# The line draws out from the middle, the name rises into place and its letters close in, the words fade in after
	_plate_line.pivot_offset = Vector2(_plate_line.size.x * 0.5, 0)
	_plate_line.scale.x = 0.0
	_plate_name.modulate.a = 0.0
	_plate_words.modulate.a = 0.0
	_plate_name.position.y += 18
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_plate_line, "scale:x", 1.0, 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(_plate_name, "modulate:a", 1.0, 0.35).set_delay(0.12)
	tw.tween_property(_plate_name, "position:y", _plate_name.position.y - 18, 0.5).set_delay(0.12) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: big.spacing_glyph = int(v), 22.0, 6.0, 0.9).set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)
	tw.tween_property(_plate_words, "modulate:a", 1.0, 0.45).set_delay(0.5)
	Audio.play("swish", -10.0, 0.05)


func _bar(top: bool) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.03, 0.02, 0.06)
	r.anchor_left = 0.0
	r.anchor_right = 1.0
	r.anchor_top = 0.0 if top else 1.0 - BAR
	r.anchor_bottom = BAR if top else 1.0
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	r.pivot_offset = Vector2(0, 0)
	r.resized.connect(func() -> void: r.pivot_offset = Vector2(0, 0 if top else r.size.y))
	return r


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.05, 0.2))
	l.add_theme_constant_override("outline_size", 12)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l
