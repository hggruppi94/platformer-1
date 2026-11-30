extends Node

# Autoload "PlayMap": where the player spends their time, for studying how the game's played (Hayden, 30 Nov 2026:
# "that feeds right into studying gameplay how long someone spends in certain areas"). Every SAMPLE seconds, while
# playing (not paused, not loading, not in a menu that pauses), it adds one to the square of ground she's standing on
# (CELL metres) in the place she's in, and SAMPLE seconds to that place's time. That's all it keeps: no names, no
# inputs, nothing else.
#
# It stays on this computer: one file per save slot (user://play_map.json for slot 1, play_map_slot2.json...), written
# when the game saves and every SAVE_EVERY seconds, and never sent anywhere. tools/capture_play_map.gd turns it into
# heatmap pictures over a top-down view of each place. Starting a new game in a slot clears its map.
#
# The idea of sampling the player's spot on a fixed beat, skipping paused or unfocused time, and drawing it over a
# top-down picture of each level comes from Playtest Lens (Onefixer/playtest-lens, MIT); this is our own, much smaller.
# Tools and tests (run with --script) never record or write unless they switch `recording` on themselves.

const SAMPLE := 1.0                              # seconds between samples
const CELL := 4.0                                # metres a side of one square
const SAVE_EVERY := 60.0
const VERSION := 1

var data := {}                                   # scene path -> {"seconds": s, "cells": {"x,z": samples}}
var recording := true
var _t := 0.0
var _since_save := 0.0
var _dirty := false
var _focused := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	recording = not Game._tool_run()
	Game.saved.connect(write)
	load_for_slot()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		write()


static func path_for(slot: int) -> String:
	return "user://play_map.json" if slot <= 1 else "user://play_map_slot%d.json" % slot


func file_path() -> String:
	return path_for(int(Game.slot))


func load_for_slot() -> void:
	data = {}
	_dirty = false
	if not recording or not FileAccess.file_exists(file_path()):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(file_path()))
	if parsed is Dictionary and parsed.get("places") is Dictionary:
		data = parsed.places


func clear() -> void:
	# A new game in this slot: its map starts empty
	data = {}
	_dirty = true
	write()


func write() -> void:
	if not recording or not _dirty:
		return
	var f := FileAccess.open(file_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": VERSION, "cell": CELL, "places": data}))
		_dirty = false
		_since_save = 0.0


func _process(delta: float) -> void:
	if not recording:
		return
	_since_save += delta
	if _since_save >= SAVE_EVERY:
		write()
	_t += delta
	if _t < SAMPLE:
		return
	_t -= SAMPLE
	sample()


func sample() -> bool:
	# One sample of where she is now (false if there's nothing to count)
	if not _focused or Loading.busy:
		return false
	var scene := get_tree().current_scene
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if scene == null or player == null or not player.is_inside_tree() or scene.scene_file_path == "":
		return false
	var at := player.global_position
	var key := scene.scene_file_path
	if not data.has(key):
		data[key] = {"seconds": 0.0, "cells": {}}
	var place: Dictionary = data[key]
	place["seconds"] = float(place.get("seconds", 0.0)) + SAMPLE
	var cell := "%d,%d" % [floori(at.x / CELL), floori(at.z / CELL)]
	var cells: Dictionary = place["cells"]
	cells[cell] = int(cells.get(cell, 0)) + 1
	_dirty = true
	return true


func seconds_in(scene_path: String) -> float:
	return float(data.get(scene_path, {}).get("seconds", 0.0))
