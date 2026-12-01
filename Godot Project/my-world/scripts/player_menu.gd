extends CanvasLayer

# Autoload "PlayerMenu": one menu for everything the player looks at or changes, on sheets side by side:
#   Quests · Goals · Map · Calendar · Hero · Bag · Skate · Settings · Save
# Tab (Back on a controller; both can be changed in Settings > Controls) opens it on Quests. The old keys still go
# straight to their sheet: Q (the quest log) and M (the map, LB on a controller), and pressing one again on its own
# sheet closes the menu, like they used to. Inside it, Q / E or LB / RB go from sheet to sheet, the mouse clicks the
# tabs, and the arrows or the d-pad and Enter or A work the buttons. Tab, Esc and B close it. The game is paused under
# it, and it won't open in a conversation, the character creator, a shop or over the pause menu.
#
# The sheets show the game's own screens rather than copies of them: the quest log (scripts/quests.gd log_view()),
# the big map (scripts/map_screen.gd map_view()), the pause menu's settings tabs (scripts/pause_menu.gd
# settings_into()), and buttons that open the wardrobe (scripts/shop.gd) and the character creator, start Coach
# Bruno's skate lesson and show the how-to tips again.

signal sheet_changed(sheet: String)

const SHEETS := [["quests", "Quests"], ["goals", "Goals"], ["map", "Map"], ["calendar", "Calendar"], ["hero", "Hero"], ["bag", "Bag"],
	["skate", "Skate"], ["settings", "Settings"], ["save", "Save"]]
# A sentence for each sheet, under the tabs (and what the menu tour says about it: scripts/menu_tour.gd). Short words
# for young players: the menus were made friendlier after Hayden's 7 Nov 2026 playtest.
const ABOUT := {
	"quests": "People who need your help.",
	"goals": "Fun things to aim for tonight and tomorrow.",
	"map": "Where you are, and where to go.",
	"calendar": "What day it is on Earth, and what's coming up.",
	"hero": "That's you! Change your clothes or your look.",
	"bag": "Everything you've found and collected.",
	"skate": "Your rides, skate lessons and skate goals.",
	"settings": "Sound, controls, text size and more.",
	"save": "Save your game, or go home.",
}
const HOTKEYS := {"quest_log": "quests", "map": "map"}      # old keys that open the menu straight on their sheet
const SCROLL_SPEED := 700.0                                 # pixels a second, scrolling a long sheet with the stick

var sheet := "quests"
var root: Control
var _tab_row: HBoxContainer
var _tab_buttons := {}                  # sheet -> its tab Button
var _prev_hint: Label
var _next_hint: Label
var _body: VBoxContainer                # the sheet's contents, built fresh each time it's shown
var _hint: Label
var _scroll: ScrollContainer            # a long sheet that the stick and arrows scroll
var _note: Label                        # "Saved!" and the like on the Save sheet
var _confirm_new := false
var _cal_page := 0                      # the Calendar sheet: seasons on from this one (0), or back (-1)
var _suppress_sound := false
var _about: Label                       # the sentence about this sheet, under the tabs
var _hint_row: HBoxContainer            # the key "chips" along the bottom: [Q] [E] Change page  [Tab] Close
var _close: Button                      # the round X in the corner
var tour: MenuTour                      # the guided look round (scripts/menu_tour.gd)
var _blur: ShaderMaterial              # the blurred game behind (scripts/menu_backdrop.gdshader)
var auto_tour := true                   # the first open on a game starts the tour (not in headless test runs, which
                                        # drive the menu themselves: tools/test_kid_ui.gd checks the tour)


func _ready() -> void:
	layer = 45                                              # over the HUD and shops, under the pause menu
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Settings.changed.connect(_apply_look)
	Settings.device_changed.connect(_update_hints)
	_apply_look()
	get_viewport().size_changed.connect(_fit)


func is_open() -> bool:
	return root.visible


func showing(which: String) -> bool:
	return is_open() and sheet == which


func can_open() -> bool:
	# Not over the pause menu or a bed (they pause the game), a conversation, the character creator, a shop or the
	# wardrobe, or Coach Bruno's offer of a lesson
	return not get_tree().paused and not Dialogue.is_active() and not Creator.is_open() and not Shop.is_open() \
		and not SkateLesson.is_offering()


# ----------------------------------------------------------------------------- open / close
func open(at := "quests") -> void:
	if is_open():
		show_sheet(at)
		return
	if not can_open():
		return
	_cal_page = 0
	root.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.play("ui_accept", -4.0, 0.0)
	show_sheet(at)
	UiJuice.pop_in(root.get_node("Outer/Panel"), 0.92)    # pops open (scripts/ui_juice.gd)
	# The first time it's opened with Tab (on Quests), the tour starts. Not in headless runs (the tests drive the menu
	# themselves), nor when a key opened it straight on another sheet (M for the map).
	if auto_tour and at == "quests" and DisplayServer.get_name() != "headless" and Settings.tips \
			and not Dialogue.flags.has(MenuTour.FLAG):
		start_tour()


func start_tour() -> void:
	# The guided look round: opens the menu if it isn't open, and walks through every sheet
	if not is_open():
		auto_tour = false                                   # (so open() doesn't start it a second time)
		open("quests")
		auto_tour = true
		if not is_open():
			return
	var steps: Array = [["quests", "Your menu! The game waits here."]]
	for pair in SHEETS:
		var line := "%s: %s" % [pair[1], ABOUT[pair[0]]]
		if pair[0] == "quests":
			line += " Press %s (or click a picture) to see the next page." % ("RB" if Settings.last_device == "pad" else "E")
		steps.append([pair[0], line])
	steps.append(["quests", "That's it! {player_menu} opens this menu."])
	tour.start(steps)


func touring() -> bool:
	return tour != null and tour.is_on()


func close() -> void:
	if not is_open():
		return
	if touring():
		tour.stop(true)
	_clear()
	root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Audio.play("ui_back", -4.0, 0.0)


func toggle_sheet(which: String) -> void:
	# A sheet's own key: opens the menu there, or goes there, or (already there) closes the menu
	if showing(which):
		close()
	elif is_open():
		show_sheet(which)
	else:
		open(which)


func step(by: int) -> void:
	var i := _index(sheet) + by
	if i >= 0 and i < SHEETS.size():
		show_sheet(SHEETS[i][0])


func _index(which: String) -> int:
	for i in SHEETS.size():
		if SHEETS[i][0] == which:
			return i
	return -1


func _input(event: InputEvent) -> void:
	Settings.note_device(event)
	if PauseMenu.is_rebinding():
		return                                              # a new key or button for the Settings sheet: let it through
	if not is_open():
		# Tab here, before the menus' own focus moving can take it (Q and M wait for _unhandled_input, below)
		if event.is_action_pressed("player_menu") and can_open():
			get_viewport().set_input_as_handled()
			open("quests")
		return
	var by := 0
	if event.is_action_pressed("menu_prev"):
		by = -1
	elif event.is_action_pressed("menu_next"):
		by = 1
	var hot := ""
	for action in HOTKEYS:
		if event.is_action_pressed(action):
			hot = HOTKEYS[action]
	if by != 0 and touring():
		get_viewport().set_input_as_handled()
		tour.step(by)
		return
	if by != 0:
		# Q is the quest log's key too: on the first sheet (Quests) there's nowhere back to go, so it closes, like
		# the quest log always did. LB (the map) on the first sheet does nothing.
		get_viewport().set_input_as_handled()
		var i := _index(sheet) + by
		if i >= 0 and i < SHEETS.size():
			step(by)
		elif hot == sheet:
			close()
	elif hot != "":
		get_viewport().set_input_as_handled()
		toggle_sheet(hot)
	elif event.is_action_pressed("player_menu") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		get_viewport().set_input_as_handled()              # controller B (Godot's ui_cancel is only Esc)
		close()


func _unhandled_input(event: InputEvent) -> void:
	# The old keys, from the game: Q for the quest log, M for the map. After the screens on top (a name being typed in
	# the creator, say) have had them.
	if is_open() or not can_open():
		return
	for action in HOTKEYS:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			open(HOTKEYS[action])
			return


func _process(delta: float) -> void:
	if not is_open() or _scroll == null or not is_instance_valid(_scroll):
		return
	# A long sheet with nothing to pick in it (the quest log, the bag) scrolls with the stick, the d-pad or the arrows
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null or _tab_buttons.values().has(owner):
		var dy := Input.get_axis("ui_up", "ui_down")
		if dy != 0.0:
			_scroll.scroll_vertical += roundi(dy * SCROLL_SPEED * delta / maxf(Engine.time_scale, 0.1))


# ----------------------------------------------------------------------------- sheets
func show_sheet(which: String) -> void:
	if _index(which) < 0:
		return
	var changed := which != sheet
	sheet = which
	_confirm_new = false
	for s in _tab_buttons:
		(_tab_buttons[s] as Button).set_pressed_no_signal(s == sheet)
	_about.text = ABOUT.get(sheet, "")
	_fill()
	if changed:
		Audio.play("ui_move", -8.0, 0.0)
		UiJuice.bounce(_tab_buttons[sheet], 0.1)
		UiJuice.bounce(_about, 0.05)
	sheet_changed.emit(sheet)


func _clear() -> void:
	# The quest log and the map belong to their own scripts: they're only lent to the sheet
	_scroll = null
	_note = null
	for v in [Quests.log_view_node(), TownMap.map_view_node()]:
		if v and v.get_parent():
			v.get_parent().remove_child(v)
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()


func _fill() -> void:
	_clear()
	var first: Control = null
	match sheet:
		"quests":
			first = _sheet_quests()
		"goals":
			first = _sheet_goals()
		"map":
			first = _sheet_map()
		"calendar":
			first = _sheet_calendar()
		"hero":
			first = _sheet_hero()
		"bag":
			first = _sheet_bag()
		"skate":
			first = _sheet_skate()
		"settings":
			first = _sheet_settings()
		"save":
			first = _sheet_save()
	_focus(first if first else _tab_buttons[sheet])
	if touring():
		tour.call("_focus_next")
	_update_hints()
	_fit.call_deferred()


func _fit() -> void:
	# At the bigger text sizes (or on a small or square screen) the whole menu shrinks to fit rather than running off
	# the edges (scripts/ui_style.gd)
	if is_open():
		UiStyle.fit_full_screen(root, root.get_node("Outer"))
		if touring():
			tour.call("_place")


func _sheet_quests() -> Control:
	_scroll = _scroller()
	var box := _scroll.get_child(0) as VBoxContainer
	box.add_child(Quests.cards_view())                    # each quest as a card (scripts/quests.gd)
	var full := Quests.log_view()                          # the whole log as text: kept up to date, not shown
	full.visible = false
	box.add_child(full)
	var extra := Quests.extras_text()
	if extra != "":
		var r := RichTextLabel.new()
		r.name = "Extras"
		r.bbcode_enabled = true
		r.fit_content = true
		r.scroll_active = false
		r.text = extra
		r.add_theme_font_size_override("normal_font_size", _fs(20))
		r.add_theme_font_size_override("bold_font_size", _fs(22))
		box.add_child(r)
	# Buttons under the log: skip a step of a quest that allows it (the First Night), or start the First Night on a
	# save that's never had it (it's offered, never forced: scripts/first_night.gd). The tab keeps the focus, so the
	# log opens at the top.
	for id in Quests._order:
		if Quests.is_started(id) and Quests.can_skip(id):
			var q_name := str(Quests.quest(id).get("name", id))
			var b := _button("Skip this step of %s" % q_name, func():
				Quests.skip(id)
				_fill(), box)
			b.name = "Skip " + id
	if not Quests.is_started(FirstNight.ID) and not Game.needs_creator:
		var b := _button("Start The First Night (a guided first hour)", func():
			FirstNight.start()
			_fill(), box)
		b.name = "Start first_night"
	return null


func _sheet_goals() -> Control:
	# What to aim for next, across everything (scripts/nights.gd goals()): tonight, next, and tomorrow night
	_scroll = _scroller()
	var box := _scroll.get_child(0) as VBoxContainer
	for part in Nights.goals():
		_heading(str(part[0]), box, 26)
		for text in part[1]:
			var r := RichTextLabel.new()
			r.bbcode_enabled = true
			r.fit_content = true
			r.scroll_active = false
			r.text = str(text)
			r.add_theme_font_size_override("normal_font_size", _fs(20))
			r.add_theme_font_size_override("bold_font_size", _fs(22))
			box.add_child(r)
		_gap(box)
	return null


func _sheet_map() -> Control:
	var view := TownMap.map_view()
	_body.add_child(view)
	return null


func _sheet_calendar() -> Control:
	# Earth's calendar (scripts/clock.gd): a season as four weeks, Monday to Sunday, with today ringed, the weekends
	# and school holidays shaded and what's on each day (scripts/festival.gd events_on()); then what's coming up.
	# Two buttons look at the seasons before and after.
	_scroll = _scroller()
	var box := _scroll.get_child(0) as VBoxContainer
	var today := Clock.earth_day()
	var first_day := today - Clock.season_day() + 1 + _cal_page * Clock.SEASON_DAYS
	_heading("%s, Year %d" % [Clock.season_name(first_day), Clock.year(first_day)], box)
	_line("Today is %s. %s" % [Clock.date_string(), _school_line()], true, box)
	if Clock.seasons_open.size() >= 2 and HummingOak.awake():
		_line("Change seasons at the Season Dial.", true, box).name = "Dial hint"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var back := _button("◀ Last season", func():
		_cal_page -= 1
		_fill()
		_focus(_body.find_child("Cal back", true, false) as Control), row)
	back.name = "Cal back"
	back.custom_minimum_size.x = _fs(220)
	var on := _button("Next season ▶", func():
		_cal_page += 1
		_fill()
		_focus(_body.find_child("Cal next", true, false) as Control), row)
	on.name = "Cal next"
	on.custom_minimum_size.x = _fs(220)
	if _cal_page != 0:
		var now := _button("This season", func():
			_cal_page = 0
			_fill(), row)
		now.custom_minimum_size.x = _fs(220)
	if not Clock.is_open(first_day):
		_frosted_page(Clock.season(first_day), box)
	else:
		var grid := GridContainer.new()
		grid.name = "Calendar grid"
		grid.columns = 7
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		box.add_child(grid)
		for wd in Clock.WEEKDAYS:
			var head := _line(str(wd).substr(0, 3), false, grid)
			head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			head.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
		for k in Clock.SEASON_DAYS:
			grid.add_child(_cal_cell(first_day + k, today))
	_gap(box)
	_heading("Coming up", box, 26)
	var shown := 0
	for k in range(1, Clock.YEAR_DAYS):
		if not Clock.is_open(today + k):
			break                                # a locked season: the calendar skips on from here
		for e in Festival.events_on(today + k):
			_line("%s  (%s): %s" % [Clock.date_string(today + k), _in_days(k), e], true, box)
			shown += 1
		if shown >= 4:
			break
	return back


func _frosted_page(season: String, box: Control) -> void:
	# A season Stars Hollow hasn't got yet (plan item 20): a page frosted over, with a hint about the portal world
	# it's waiting in (Portals.season_world())
	var page := PanelContainer.new()
	page.name = "Frosted page"
	page.custom_minimum_size = Vector2(_fs(860), _fs(230))
	var look := StyleBoxFlat.new()
	look.set_corner_radius_all(14)
	look.bg_color = Color(0.78, 0.86, 0.98, 0.85)
	look.border_color = Color(1, 1, 1, 0.9)
	look.set_border_width_all(4)
	page.add_theme_stylebox_override("panel", look)
	box.add_child(page)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(v)
	var flake := Label.new()
	flake.text = "❄"
	flake.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flake.add_theme_font_size_override("font_size", _fs(64))
	flake.add_theme_color_override("font_color", Color(1, 1, 1))
	v.add_child(flake)
	var what := Label.new()
	what.name = "Frosted hint"
	what.text = season_hint(season)
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.add_theme_font_size_override("font_size", _fs(22))
	what.add_theme_color_override("font_color", Color(0.2, 0.25, 0.45))
	v.add_child(what)


static func season_hint(season: String) -> String:
	var w := Portals.season_world(season)
	var hints := {"winter": "frozen in a moment, somewhere far north in the Void",
		"summer": "where the music's stopped", "spring": "in misty hills where day and night won't settle"}
	var where: String = hints.get(season, "in the Void")
	if w.is_empty() or w.get("scene", "") == "" or not str(w.id) in Portals.quakes:
		return "%s hasn't come to Stars Hollow yet.\nIt's locked away in a portal world, %s." % [season.capitalize(), where]
	return "%s hasn't come to Stars Hollow yet.\nIt's locked away in %s. Mend it and %s comes!" % [
		season.capitalize(), str(w.name), season]


func _cal_cell(on_day: int, today: int) -> Control:
	var cell := PanelContainer.new()
	cell.name = "Day %d" % Clock.season_day(on_day)
	cell.custom_minimum_size = Vector2(_fs(118), _fs(64))
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var look := StyleBoxFlat.new()
	look.set_corner_radius_all(6)
	look.bg_color = Color(0.22, 0.16, 0.34, 0.9)
	if not Clock.is_school_day(on_day):
		look.bg_color = Color(0.3, 0.22, 0.42, 0.95)          # weekends and holidays: no school
	if on_day < today:
		look.bg_color = look.bg_color.darkened(0.35)
	if on_day == today:
		look.border_color = Color(1, 0.85, 0.4)
		look.set_border_width_all(3)
	cell.add_theme_stylebox_override("panel", look)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	cell.add_child(v)
	var num := Label.new()
	num.text = str(Clock.season_day(on_day))
	num.add_theme_font_size_override("font_size", _fs(20))
	v.add_child(num)
	var notes: Array[String] = Festival.events_on(on_day)
	var hol := Clock.school_holiday(on_day)
	if notes.is_empty() and hol != "" and (Clock.season_day(on_day) == 1 or Clock.school_holiday(on_day - 1) == ""):
		var h := hol.trim_prefix("the ")
		notes.append(h.left(1).to_upper() + h.substr(1))
	if not notes.is_empty():
		var what := Label.new()
		what.text = notes[0].get_slice(",", 0)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		what.add_theme_font_size_override("font_size", _fs(14))
		what.add_theme_color_override("font_color", Color(1, 0.75, 0.5))
		v.add_child(what)
	return cell


func _school_line() -> String:
	var hol := Clock.school_holiday()
	if hol != "":
		return "No school: it's %s!" % hol
	if Clock.is_weekend():
		return "No school: it's the weekend!"
	return "Old Oak Elementary is open, 8 AM to 3 PM."


static func _in_days(k: int) -> String:
	return "tomorrow" if k == 1 else "in %d days" % k


func _sheet_hero() -> Control:
	var hero: Dictionary = Game.hero
	_heading(Hero.display_name(hero))
	var body: Dictionary = Hero.body_of(hero)
	_line("%s / %s   ·   %s" % [Hero.pronoun(hero, "they").capitalize(), Hero.pronoun(hero, "them"), body.get("name", "")])
	_line("Level %d   ·   XP %d / %d   ·   HP %d / %d   ·   MP %d / %d" % [Game.level, Game.xp, Game.xp_to_next(), Game.hp,
		Game.max_hp, Game.mp, Game.max_mp])
	var worn := []
	for slot in Game.outfit:
		var id := str(Game.outfit[slot])
		if id != "" and Shop.items.has(id):
			worn.append(str(Shop.items[id].name))
	_line("Wearing: " + (", ".join(worn) if not worn.is_empty() else "your own look"), true)
	_gap()
	var first := _button("Your wardrobe", func():
		close()
		Shop.open("Wardrobe"))                              # (scripts/shop.gd: what you and your friends wear)
	first.name = "Wardrobe"
	var remake := _button("Change your hero...", func():
		close()
		Creator.open())                                     # back to the character creator: body, hair, name and all
	remake.name = "Change hero"
	remake.disabled = get_tree().get_first_node_in_group("player") == null
	return first


func _sheet_bag() -> Control:
	_scroll = _scroller()
	var box := _scroll.get_child(0) as VBoxContainer
	var wallet := _heading("✦ %d sparkle%s" % [Game.sparkles, "" if Game.sparkles == 1 else "s"], box)
	wallet.name = "Sparkles"
	wallet.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	_line("Bits of broken time. Spend them!", true, box)
	if Remnants.shown():
		var rem := _heading(Remnants.words(Remnants.count), box)
		rem.name = "Remnants"
		rem.add_theme_color_override("font_color", Color(0.55, 1.0, 0.45))
		_line("Rare crystals. Harvest them with Bramble.", true, box)
	var things := []
	var clothes := []
	var places := []
	for id in Game.items:
		if id.begins_with("happy_place:"):                  # found, not carried (scripts/happy_place.gd)
			places.append(id.get_slice(":", 1).capitalize())
			continue
		var item: Dictionary = Shop.items.get(id, {})
		var name := str(item.get("name", id.capitalize()))
		(clothes if Shop.wearable(id) else things).append(name)
	_gap(box)
	_heading("Things", box, 26)
	var t := _line(", ".join(things) if not things.is_empty() else "Nothing yet. There's a skateboard at the Skate Park!", true, box)
	t.name = "Things"
	_gap(box)
	_heading("Clothes (%d)" % clothes.size(), box, 26)
	_line(", ".join(clothes) if not clothes.is_empty() else "Only what you're wearing. The Clothing Boutique sells more!", true, box)
	if not places.is_empty():
		_gap(box)
		_heading("Happy places found (%d)" % places.size(), box, 26)
		_line(", ".join(places), true, box)
	if Farm.unlocked():
		_gap(box)
		_heading("Your garden", box, 26)
		var g := _line(Farm.bag_text(), true, box)
		g.name = "Garden"
	_gap(box)
	_gadgets_page(box)
	_gap(box)
	_watches_page(box)
	if Hidden.found_count() > 0:
		_gap(box)
		_hidden_page(box)
	var spots: GDScript = load("res://scripts/friend_spots.gd")
	if int(spots.call("found_count")) > 0:
		_gap(box)
		_friend_spots_page(box, spots)
	return null


func _hidden_page(box: VBoxContainer) -> void:
	# The hidden places (scripts/hidden_places.gd): how many found, the found ones by name and ??? for the rest. No
	# hints: finding them is the fun. Only shown once one's been found, so the Bag never gives them away.
	var head := _heading("Hidden places: %d of %d found" % [Hidden.found_count(), Hidden.PLACES.size()], box, 26)
	head.name = "Hidden Places"
	for world in [["earth", "Stars Hollow"], ["void", "The Void"]]:
		var names := []
		for p in Hidden.places_in(world[0]):
			names.append(str(p.name) if Hidden.is_found(p.id) else "???")
		var line := _line("%s: %s" % [world[1], ", ".join(names)], true, box)
		line.name = "Hidden " + str(world[0])


func _friend_spots_page(box: VBoxContainer, spots: GDScript) -> void:
	# The friend spots (scripts/friend_spots.gd), like the hidden places: found ones by name, ??? for the rest, only
	# once one's been found
	var head := _heading("Friend spots: %d of %d found" % [int(spots.call("found_count")), spots.SPOTS.size()], box, 26)
	head.name = "Friend Spots"
	var names := []
	for s in spots.SPOTS:
		names.append(str(s.name) if spots.call("is_found", str(s.id)) else "???")
	var line := _line(", ".join(names), true, box)
	line.name = "Friend Spot Names"


func _gadgets_page(box: VBoxContainer) -> Control:
	# Her gadgets (scripts/arsenal.gd): each one's version, ammo and upgrades, and a button for each of its two mod
	# slots that swaps in the next mod she owns (or nothing). Says what the mods and the combo do.
	var head := _heading("Gadgets", box, 26)
	head.name = "Gadgets"
	if Arsenal.mods_owned.is_empty():
		_line("Two mods fit each gadget.", true, box)
	var first: Control = null
	for id in Arsenal.owned:
		var am := Arsenal.ammo_of(id)
		var ups: Array[String] = []
		for k in Arsenal.upgrade_kinds(id):
			if Arsenal.upgrade_level(id, k) > 0:
				ups.append("%s %d" % [str(Arsenal.UPGRADES[k].name), Arsenal.upgrade_level(id, k)])
		_line("%s  V%d   ·   %s%s" % [Arsenal.gadget_name(id), Arsenal.level(id), "∞" if am < 0 else "%d / %d" % [am,
			Arsenal.max_ammo(id)], ("   ·   " + ", ".join(ups)) if not ups.is_empty() else ""], true, box)
		if Arsenal.mods_owned.is_empty():
			continue
		var row := HBoxContainer.new()
		row.name = "Mods " + id
		row.add_theme_constant_override("separation", _fs(10))
		box.add_child(row)
		var combo := _line("", true, box)
		var show := func() -> void:
			var c := Arsenal.combo_key(id)
			var ms := Arsenal.mods(id)
			var words := []
			for m in ms:
				words.append("%s: %s" % [Arsenal.MODS[m].name, Arsenal.MODS[m].says])
			if Arsenal.COMBOS.has(c):
				words.append("Combo, %s! %s" % [Arsenal.COMBOS[c].name, Arsenal.COMBOS[c].says])
			combo.text = "\n".join(words) if not words.is_empty() else "No mods in it yet."
		show.call()
		for i in Arsenal.SLOTS:
			var slot := i
			var b := _button("", func(): pass, row)
			b.name = "Slot %s %d" % [id, slot]
			b.custom_minimum_size = Vector2(_fs(250), _fs(42))
			var label := func() -> void:
				var m := str(Arsenal.slots_of(id)[slot])
				b.text = "Mod %d: %s" % [slot + 1, str(Arsenal.MODS[m].name) if m != "" else "(empty)"]
			label.call()
			b.pressed.connect(func():
				Arsenal.cycle_mod(id, slot)
				for k in Arsenal.SLOTS:
					var other := row.get_node_or_null("Slot %s %d" % [id, k]) as Button
					if other:
						var m := str(Arsenal.slots_of(id)[k])
						other.text = "Mod %d: %s" % [k + 1, str(Arsenal.MODS[m].name) if m != "" else "(empty)"]
				show.call()
				Game.save_game())
			if first == null:
				first = b
	return first


func _watches_page(box: VBoxContainer) -> void:
	# The lost watches (scripts/watches.gd): a picture of each one found, a dark outline of each still out there, and
	# a few words about whichever is picked (where it was, or a vague hint)
	var found := Watches.found_count()
	var given := Watches.given_count()
	var head := _heading("Lost watches: %d of %d found" % [found, Watches.WATCHES.size()], box, 26)
	head.name = "Watches"
	var nxt := Watches.next_reward()
	var about := "Chosen kids lost these when they landed. Dash collects them."
	if given > 0:
		about += " You've given him %d." % given
	if not Watches.to_give().is_empty():
		about += " Talk to Dash: you have %d for him!" % Watches.to_give().size()
	elif not nxt.is_empty() and found > 0:
		about += " At %d he has %s for you." % [int(nxt.at), nxt.text]
	_line(about, true, box)
	var grid := GridContainer.new()
	grid.name = "Watch Grid"
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", _fs(8))
	grid.add_theme_constant_override("v_separation", _fs(8))
	box.add_child(grid)
	var detail := _line("Pick a watch to see more.", true, box)
	detail.name = "Watch Detail"
	detail.custom_minimum_size.y = _fs(60)
	for w in Watches.WATCHES:
		var have := Watches.is_found(w.id)
		var cell := Button.new()
		cell.name = str(w.id)
		cell.custom_minimum_size = Vector2(_fs(112), _fs(132))
		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_child(inner)
		var pic := SubViewportContainer.new()
		pic.stretch = true
		pic.custom_minimum_size = Vector2(_fs(96), _fs(96))
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.add_child(Watches.icon_viewport(str(w.id), have, _fs(96)))
		inner.add_child(pic)
		var label := Label.new()
		label.text = str(w.name) if have else "???"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", _fs(13))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(label)
		var words := ("%s. %s\n%s%s" % [w.name, w.note, w.place, "  (given to Dash)" if Watches.is_given(w.id) else ""]) \
			if have else "Still lost. Hint: " + str(w.hint)
		cell.focus_entered.connect(func(): detail.text = words)
		cell.mouse_entered.connect(func(): detail.text = words)
		grid.add_child(cell)
	if Game.has_item("popper_colour:clockwork"):
		_gap(box)
		var colours: Array = StarPopper.COLOURS.keys().filter(func(c: String) -> bool:
			return c == "classic" or Game.has_item("popper_colour:" + c))
		var popper := _button("Star Popper colour: %s" % Game.popper_colour.capitalize(), func(): pass, box)
		popper.name = "Popper Colour"
		popper.pressed.connect(func():
			Game.popper_colour = colours[(colours.find(Game.popper_colour) + 1) % colours.size()]
			popper.text = "Star Popper colour: %s" % Game.popper_colour.capitalize()
			Game.equipment_changed.emit()
			Game.save_game())


func _sheet_skate() -> Control:
	_scroll = _scroller()
	var box := _scroll.get_child(0) as VBoxContainer
	var first: Control = null
	_heading("Coach Bruno's skate lesson", box, 26)
	if not Game.has_item("skateboard"):
		_line("Get the Skate Park board first!", true, box)
	else:
		var done := 0
		var steps := []
		for s in SkateLesson.STEPS:
			var ok := Dialogue.flags.has("skate_lesson_" + s.id)
			done += 1 if ok else 0
			steps.append(("✓ " if ok else "○ ") + str(s.id).capitalize())
		_line("%d of %d steps done:   %s" % [done, steps.size(), "   ".join(steps)], true, box)
		var text := "Stop the skate lesson" if SkateLesson.active else ("Take the lesson again" if SkateLesson.is_done()
			else ("Carry on with the lesson" if done > 0 else "Start the skate lesson"))
		first = _button(text, func():
			close()
			if SkateLesson.active:
				SkateLesson.stop()
			else:
				SkateLesson.start(), box)
		first.name = "Lesson"
	_gap(box)
	# Your rides: the skateboard, and any built at Zippy's Tune-Up from a schematic (scripts/schematics.gd)
	_heading("Your ride", box, 26)
	var row := HFlowContainer.new()                        # wraps onto a second line when there are lots
	row.name = "Rides"
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 8)
	box.add_child(row)
	for r in Schematics.rides_owned():
		var ride: Dictionary = Rides.HERO_RIDES[r]
		var on := Game.hero_ride == r
		var b := _button(("✓ " if on else "") + str(ride.name), func():
			Schematics.use_ride(r)
			show_sheet("skate"), row)
		b.name = "Ride " + r
		b.custom_minimum_size.x = _fs(210)
		b.disabled = on
	# What each one does: hover rides float over water, rocket rides fly (scripts/ride_upgrades.gd)
	var now := str(RideUpgrades.tier(Game.hero_ride))
	if now != "":
		_line("Your %s: %s.%s" % [str(Rides.HERO_RIDES[Game.hero_ride].name), now.get_slice(": ", 1),
			" In the air, hold %s to fire the rockets and fly." % Settings.prompt("jump") if Rides.HERO_RIDES[Game.hero_ride].get("flight", false) else ""], true, box)
	var locked := Rides.HERO_ORDER.size() - Schematics.rides_owned().size()
	if locked > 0:
		_line("%s ride%s to unlock (you're Lv %d)." % [
			locked, "" if locked == 1 else "s", Game.level], true, box)
	_gap(box)
	_heading("Skate Park goals", box, 26)
	var Goals := load("res://scripts/skate_goals.gd")
	var letters := 0
	for l in Goals.LETTERS:
		letters += 1 if Dialogue.flags.has("skate_letter_" + l) else 0
	for g in Goals.GOALS:
		var ok := Dialogue.flags.has("skate_goal_" + g.id)
		var extra := "  (%d of 5 letters)" % letters if g.id == "letters" and not ok else ""
		_line("%s %s   ✦ %d%s" % ["✓" if ok else "○", g.text, g.sparkles, extra], false, box)
	_gap(box)
	# Skate runs (scripts/skate_runs.gd): two minutes at a Run Clock, best scores and medals
	_heading("Skate runs", box, 26)
	for id in SkateRuns.RUNS:
		var run: Dictionary = SkateRuns.RUNS[id]
		var got := int(SkateRuns.medals.get(id, 0))
		var names: Array = []
		for k in run.medals.size():
			names.append(("★ " if k < got else "○ ") + str(run.medals[k][0]) + " " + SkateRuns._num(int(run.medals[k][1])))
		_line("%s (%s): best %s   %s" % [run.name, "Stars Hollow" if run.scene == SkateRuns.EARTH else "The Void",
			SkateRuns._num(int(SkateRuns.best[id])) if SkateRuns.best.has(id) else "not yet", "  ".join(names)], false, box)
	_gap(box)
	# Gaps (scripts/skate_gaps.gd): the ones found, and where to look for the rest
	_heading("Gaps found: %d of %d" % [Gaps.found_count(), Gaps.all_ids().size()], box, 26)
	for id in Gaps.all_ids():
		var gi := Gaps.info(id)
		if Gaps.is_found(id):
			_line("✓ %s   %d points" % [gi.name, gi.points], false, box)
		else:
			_line("○ ???   (%s)" % gi.where, false, box)
	_gap(box)
	_heading("How-to tips", box, 26)
	var tips := _button("Show the how-to tips again", func():
		close()
		Tips.replay(), box)
	tips.name = "Tips"
	return first if first else tips


func _sheet_settings() -> Control:
	var holder := VBoxContainer.new()
	holder.name = "Settings"
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override("separation", 10)
	_body.add_child(holder)
	var tabs := PauseMenu.settings_into(holder)
	return tabs.get_tab_bar()


func _sheet_save() -> Control:
	_heading("Your game")
	_line("It saves by itself every little while, and when you quit.", true)
	_gap()
	var first := _button("Save now", func():
		Game.save_game()
		if _note:
			_note.text = "Saved! ✓")
	first.name = "Save now"
	for way in PauseMenu.way_home():
		_button(way[0], func():
			close()
			(way[1] as Callable).call())
	var again := _button("New game...", func():
		_confirm_new = true
		_fill_confirm())
	again.name = "New game"
	var quit := _button("Save and quit", func():
		Game.save_game()
		get_tree().quit())
	quit.name = "Quit"
	_note = _line("", false)
	_note.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
	return first


func _fill_confirm() -> void:
	_clear()
	_heading("Start a new game?")
	_line("This erases your saved progress: your hero, level, sparkles and items.", true)
	_gap()
	var keep := _button("No, keep playing", func(): show_sheet("save"))
	keep.name = "Keep playing"
	_button("Yes, start over", func():
		close()
		Game.new_game())
	_focus(keep)


# ----------------------------------------------------------------------------- building blocks
func _scroller() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.follow_focus = true
	UiStyle.scroll_bar(s)                                # a bar on the side you can see and drag
	_body.add_child(s)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	s.add_child(box)
	return s


func _heading(text: String, parent: Node = null, size := 32) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Heading"                     # big gold lettering (scripts/ui_style.gd)
	l.add_theme_font_size_override("font_size", _fs(size))
	(parent if parent else _body).add_child(l)
	return l


func _line(text: String, wrap := false, parent: Node = null) -> Label:
	var l := Label.new()
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = _fs(300)
	(parent if parent else _body).add_child(l)
	return l


func _gap(parent: Node = null) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = _fs(8)
	(parent if parent else _body).add_child(c)


func _button(text: String, cb: Callable, parent: Node = null) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(_fs(320), _fs(46))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func():
		Audio.play("ui_accept", -4.0, 0.0)
		cb.call())
	b.focus_entered.connect(func(): if not _suppress_sound: Audio.play("ui_move", -8.0, 0.0))
	(parent if parent else _body).add_child(b)
	return b


func _focus(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	_suppress_sound = true
	c.grab_focus()
	_suppress_sound = false


func _fs(px: float) -> int:
	return roundi(px * Settings.text_scale)


func switch_prompts() -> String:
	return "LB / RB" if Settings.last_device == "pad" else "Q / E"


func _update_hints() -> void:
	var pad := Settings.last_device == "pad"
	_prev_hint.text = "◀ " + ("LB" if pad else "Q")
	_next_hint.text = ("RB" if pad else "E") + " ▶"
	var pick := "A: pick" if pad else "Enter or click: pick"
	_hint.text = "%s: change sheet      %s      %s: close" % [switch_prompts(), pick, Settings.prompt("player_menu")]
	if _hint_row == null:
		return
	for c in _hint_row.get_children():
		_hint_row.remove_child(c)
		c.queue_free()
	_chips([["LB", "RB"] if pad else ["Q", "E"], "Change page"])
	_chips([["A"] if pad else ["Enter"], "Pick"])
	_chips([["B"] if pad else [Settings.prompt("player_menu")], "Close"])


func _chips(what: Array) -> void:
	# [[keys...], words]: each key a little rounded "keycap", then the words
	var group := HBoxContainer.new()
	group.add_theme_constant_override("separation", _fs(5))
	for key in what[0]:
		var k := Label.new()
		k.text = str(key)
		k.add_theme_font_size_override("font_size", _fs(17))
		k.add_theme_color_override("font_color", UiStyle.INK)
		k.add_theme_constant_override("outline_size", 0)
		var cap := UiStyle.box(Color(1, 1, 0.8) if Settings.high_contrast else UiStyle.TEXT, _fs(7), UiStyle.INK, 2)
		cap.content_margin_left = _fs(8)
		cap.content_margin_right = _fs(8)
		cap.content_margin_top = _fs(1)
		cap.content_margin_bottom = _fs(1)
		cap.border_width_bottom = _fs(4)
		k.add_theme_stylebox_override("normal", cap)
		group.add_child(k)
	var words := Label.new()
	words.text = str(what[1])
	words.add_theme_font_size_override("font_size", _fs(18))
	group.add_child(words)
	var gap := Control.new()
	gap.custom_minimum_size.x = _fs(26)
	group.add_child(gap)
	_hint_row.add_child(group)


# ----------------------------------------------------------------------------- look
func _build() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = Color(0.05, 0.02, 0.1, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blur := ShaderMaterial.new()                       # the game blurred behind, like the pause menu's
	blur.shader = PauseMenu.BACKDROP
	dim.material = blur
	_blur = blur
	root.add_child(dim)
	var outer := MarginContainer.new()
	outer.name = "Outer"
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(outer)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	outer.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)       # the tabs sit right on the page
	margin.add_child(v)
	# The tabs along the top, with which keys go left and right
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	_prev_hint = Label.new()
	_prev_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_prev_hint)
	_tab_row = HBoxContainer.new()
	_tab_row.name = "Tabs"
	_tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_row.add_theme_constant_override("separation", 6)
	top.add_child(_tab_row)
	for pair in SHEETS:
		var which: String = pair[0]
		var b := Button.new()
		b.name = "Tab " + which
		b.text = pair[1]
		b.icon = UiIcons.get_icon(which)                # a picture over the word, for players who can't read yet
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.tooltip_text = ABOUT.get(which, "")
		b.toggle_mode = true
		b.theme_type_variation = "SheetTab"             # a folder tab on the sheet's page (scripts/ui_style.gd)
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		b.pressed.connect(func():
			b.set_pressed_no_signal(true)                   # clicking the open tab keeps it lit
			show_sheet(which))
		b.focus_entered.connect(func(): if not _suppress_sound: Audio.play("ui_move", -8.0, 0.0))
		_tab_row.add_child(b)
		_tab_buttons[which] = b
	_next_hint = Label.new()
	_next_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_next_hint)
	# A big round X to close it, for the mouse (and little fingers on a trackpad)
	_close = Button.new()
	_close.name = "Close"
	_close.icon = UiIcons.get_icon("close")
	_close.flat = true
	_close.focus_mode = Control.FOCUS_NONE
	_close.tooltip_text = "Close the menu"
	_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close.pressed.connect(close)
	top.add_child(_close)
	# The sheet itself: a page the open tab joins onto, with a sentence at the top saying what's on it
	var page := PanelContainer.new()
	page.name = "Page"
	page.theme_type_variation = "SheetPanel"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	page.add_child(pv)
	_about = Label.new()
	_about.name = "About"
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.modulate = Color(0.85, 1.0, 0.95)
	pv.add_child(_about)
	_body = VBoxContainer.new()
	_body.name = "Sheet"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	pv.add_child(_body)
	# Along the bottom: what to press, as little key pictures ("chips") with a word or two each
	_hint_row = HBoxContainer.new()
	_hint_row.name = "Hints"
	_hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_hint_row)
	_hint = Label.new()                                     # the same as one line of text (tests read it)
	_hint.name = "Hint"
	_hint.visible = false
	v.add_child(_hint)
	tour = MenuTour.new(self)
	root.add_child(tour)


func _apply_look() -> void:
	root.theme = PauseMenu.make_theme()
	(root.get_node("Backdrop") as ColorRect).material = null if Settings.high_contrast else _blur
	var outer := root.get_node("Outer") as MarginContainer
	for side in ["left", "right"]:
		outer.add_theme_constant_override("margin_" + side, _fs(24))
	for side in ["top", "bottom"]:
		outer.add_theme_constant_override("margin_" + side, _fs(24))
	for b in _tab_buttons.values():
		(b as Button).custom_minimum_size = Vector2(_fs(84), _fs(76))
		(b as Button).add_theme_constant_override("icon_max_width", _fs(38))
		(b as Button).add_theme_font_size_override("font_size", _fs(19))
	_close.add_theme_constant_override("icon_max_width", _fs(44))
	_about.add_theme_font_size_override("font_size", _fs(20))
	_hint.add_theme_font_size_override("font_size", _fs(17))
	tour.apply_look()
	_update_hints()
	_fit.call_deferred()
