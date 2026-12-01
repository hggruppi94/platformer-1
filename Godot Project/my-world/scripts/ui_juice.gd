extends Node

# Autoload "UiJuice": makes every menu feel alive without each menu doing it (Hayden, 1 Dec 2026: "improve the menu
# UI"). Ideas from open-source Godot menu kits, read first (Hayden's rule), nothing copied:
#   - Maaack/Godot-Game-Template's UI Sound Controller (MIT): one node hooks every button as it joins the tree
#     (SceneTree.node_added), so no menu has to remember to.
#   - paufau/godot-interaction-feedback (MIT): a button grows a little on hover or focus and squishes when pressed,
#     springing back with a "back" ease, the height lagging a touch behind the width.
#   - ViMayer/Godotwind-UI-Animator (MIT) and CiaNCI-Studio/UiJuicer (MIT): named pop-in and slide-in presets for
#     panels and lists.
#
# What it does:
#   - Every Button (not ones with meta "no_juice", and never in the 3D world's SubViewports) grows to HOVER_SCALE
#     while focused or under the mouse, squishes to PRESS_SCALE when pressed and springs back.
#   - The mouse moving onto a button gives it the focus, so the mouse and the controller share one highlight (and the
#     menus' own "move" sound plays for both).
#   - pop_in(panel) and stagger_in(controls) for menus opening: a panel pops up from a little smaller, and a page's
#     buttons drop in one after another.
#   - Settings.reduce_motion: no growing, squishing or popping, just the focus ring.
# The menus keep their own sounds (scripts/pause_menu.gd, player_menu.gd ...).

const HOVER_SCALE := 1.06
const PRESS_SCALE := 0.92
const GROW_TIME := 0.16
const PRESS_TIME := 0.07
const SPRING_TIME := 0.28
const POP_TIME := 0.26
const STAGGER := 0.035           # seconds between each button dropping in
const DROP := 18.0               # pixels a button drops in from

var enabled := true              # tests can switch it off


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # menus open over a paused game
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("no_juice"):
		_hook.call_deferred(n)


func _hook(b: BaseButton) -> void:
	if not is_instance_valid(b) or b.has_meta("ui_juice") or b.has_meta("no_juice"):
		return
	b.set_meta("ui_juice", true)
	b.focus_entered.connect(_grow.bind(b, true))
	b.focus_exited.connect(_grow.bind(b, false))
	b.mouse_entered.connect(_mouse_in.bind(b))
	b.mouse_exited.connect(func(): if not b.has_focus(): _grow(b, false))
	b.button_down.connect(_press.bind(b))
	b.button_up.connect(func(): _grow(b, b.has_focus() or b.is_hovered()))


func calm() -> bool:
	# No motion: switched off, Reduce motion, or a headless test run (which measures buttons where they are)
	return not enabled or bool(Settings.reduce_motion) or DisplayServer.get_name() == "headless"


func _mouse_in(b: BaseButton) -> void:
	if b.disabled or b.focus_mode == Control.FOCUS_NONE:
		_grow(b, true)
		return
	if not b.has_focus() and b.is_visible_in_tree():
		b.grab_focus()                                  # (focus_entered grows it, and the menu plays its sound)


func _tween(b: Control) -> Tween:
	var old = b.get_meta("ui_juice_tween") if b.has_meta("ui_juice_tween") else null   # (a null default still errors)
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var t := b.create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	b.set_meta("ui_juice_tween", t)
	return t


func _grow(b: Control, on: bool) -> void:
	if not is_instance_valid(b) or not b.is_inside_tree():
		return
	if calm():
		b.scale = Vector2.ONE
		return
	b.pivot_offset = b.size * 0.5
	var k := HOVER_SCALE if on and not (b is BaseButton and (b as BaseButton).disabled) else 1.0
	var t := _tween(b)
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(b, "scale:x", k, GROW_TIME)
	t.tween_property(b, "scale:y", k, GROW_TIME * 1.6)   # the height lags a little behind: a springy look


func _press(b: Control) -> void:
	if calm() or not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var t := _tween(b)
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(b, "scale", Vector2(PRESS_SCALE * 1.03, PRESS_SCALE), PRESS_TIME)
	t.set_trans(Tween.TRANS_ELASTIC)
	t.tween_property(b, "scale", Vector2.ONE * HOVER_SCALE, SPRING_TIME)


# ----------------------------------------------------------------------------- menus opening
func pop_in(c: Control, from := 0.86, fits := false) -> void:
	# A window popping open: from a little smaller and see-through, overshooting a touch. fits: the window is kept on
	# the screen by UiStyle.keep_on_screen (it sets the scale itself), so the pop goes on top of its fitted size.
	if not is_instance_valid(c):
		return
	if calm():
		if fits:
			UiStyle.shrink_to_fit(c)
		else:
			c.scale = Vector2.ONE
		c.modulate.a = 1.0
		return
	if not fits:
		c.pivot_offset = c.size * 0.5
	var step := func(k: float) -> void:
		if not is_instance_valid(c):
			return
		if fits:
			UiStyle.shrink_to_fit(c)                    # the fitted scale (and its pivot), then the pop on top
			c.scale *= k
		else:
			c.scale = Vector2.ONE * k
	step.call(from)
	c.modulate.a = 0.0
	var t := _tween(c)
	t.set_parallel(true)
	t.tween_property(c, "modulate:a", 1.0, POP_TIME * 0.6)
	t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_method(step, from, 1.0, POP_TIME)


func stagger_in(items: Array) -> void:
	# A page's buttons dropping in one after another. Only their look moves (a shader-free offset through
	# modulate and a wrapper-free nudge of position would fight the containers), so it's a fade and a squash-up.
	if calm():
		return
	var i := 0
	for it in items:
		var c := it as Control
		if c == null or not is_instance_valid(c):
			continue
		c.pivot_offset = Vector2(c.size.x * 0.5, c.size.y)
		c.modulate.a = 0.0
		c.scale = Vector2(0.9, 0.6)
		var t := _tween(c)
		t.tween_interval(STAGGER * i)
		t.set_parallel(true)
		t.tween_property(c, "modulate:a", 1.0, 0.12)
		t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(c, "scale", Vector2.ONE * (HOVER_SCALE if c.has_focus() else 1.0), 0.3)
		i += 1


func bounce(c: Control, amount := 0.12) -> void:
	# A little "boing" on something that just changed (a heading, a tab)
	if calm() or not is_instance_valid(c):
		return
	c.pivot_offset = c.size * 0.5
	var t := _tween(c)
	t.tween_property(c, "scale", Vector2(1.0 + amount, 1.0 - amount * 0.6), 0.08)
	t.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE, 0.45)
