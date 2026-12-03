class_name ActionLayer
extends SkeletonModifier3D

# Plays the hero's one-off ACTION clips (models/characters/hero_actions.tres, made by tools/make_action_clips.gd:
# throw, kick, roll, hurt, wave, cast...) on top of whatever the body's own AnimationPlayer is doing. The
# AnimationPlayer keeps choosing the legs' loop (idle, run, jump, fall, skate: scenes/player/player.gd and the hero
# body rework own those); this only bends the bones a clip needs, eased in and out, so a throw while running keeps
# the legs running.
#
# How much of the body a clip takes ("mask"):
#   "full"   every bone and the hips' bob (standing still)
#   "upper"  spine, chest, head and both arms (on the move, in the air, on a board)
#   "arms"   both arms only
#   "auto"   full when the player is standing on the ground, upper otherwise (the default)
#
# It sits first among the skeleton's modifiers, so the Star Popper's arm (StarPopper.PopperArm) and the job poses
# (WorkPose) still win over it where they're on. Every body on the char_kit rig has these bone names; a body without
# them simply doesn't move.

const LIBRARY := "res://models/characters/hero_actions.tres"
const UPPER := ["spine", "chest", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]
const ARMS := ["upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]

static var _library: AnimationLibrary

var player: Node3D                      # for the "auto" mask: is she standing still on the ground?
var current := ""                       # the clip playing now ("" when none), tests read it
var weight := 0.0                       # how much of it shows right now (0..1)
var time := 0.0                         # seconds into it
var posed := 0                          # bones it turned last time it ran (tests read it: the skeleton keeps its own poses)

var _clip: Animation
var _speed := 1.0
var _mask := "auto"
var _fade_in := 0.1
var _fade_out := 0.15
var _hold := false                      # a looping clip (hang) stays until stop()
var _stopping := false
var _tracks := []                       # [track index, bone index, is position, in "upper", in "arms"] for _clip


static func library() -> AnimationLibrary:
	if _library == null and ResourceLoader.exists(LIBRARY):
		_library = load(LIBRARY) as AnimationLibrary
	return _library


static func has_clip(clip: String) -> bool:
	var lib := library()
	return lib != null and lib.has_animation(clip)


static func clip_length(clip: String) -> float:
	return library().get_animation(clip).length if has_clip(clip) else 0.0


func _ready() -> void:
	active = true
	influence = 1.0


func play(clip: String, opts := {}) -> float:
	# Starts a clip from the top (or restarts it). opts: "speed" (1.0), "length" (seconds it should take instead),
	# "mask" ("auto"), "fade_in" (0.1), "fade_out" (0.15). Returns how long it'll take, 0 if there's no such clip.
	if not has_clip(clip) or get_skeleton() == null:
		return 0.0
	_clip = library().get_animation(clip)
	current = clip
	time = 0.0
	_speed = float(opts.get("speed", 1.0))
	if opts.has("length"):
		_speed = _clip.length / maxf(float(opts.length), 0.05)
	_mask = str(opts.get("mask", "auto"))
	_fade_in = float(opts.get("fade_in", 0.1))
	_fade_out = float(opts.get("fade_out", 0.15))
	_hold = _clip.loop_mode != Animation.LOOP_NONE
	_stopping = false
	if weight <= 0.0:
		weight = 0.0
	_index_tracks()
	return _clip.length / _speed if not _hold else INF


func stop(fade := 0.15) -> void:
	# Eases out of whatever's playing (a looping clip only ends this way)
	if current != "":
		_fade_out = maxf(fade, 0.01)
		_stopping = true


func playing(clip := "") -> bool:
	return current != "" and (clip == "" or clip == current)


func _index_tracks() -> void:
	_tracks.clear()
	var skel := get_skeleton()
	for t in _clip.get_track_count():
		var bone_name := str(_clip.track_get_path(t)).get_slice(":", 1)
		var bone := skel.find_bone(bone_name)
		if bone < 0:
			continue
		_tracks.append([t, bone, _clip.track_get_type(t) == Animation.TYPE_POSITION_3D, bone_name in UPPER,
			bone_name in ARMS])


func _mask_now() -> String:
	if _mask != "auto":
		return _mask
	if player and player is CharacterBody3D:
		var body := player as CharacterBody3D
		var flat := Vector2(body.velocity.x, body.velocity.z).length()
		# (Game is read through the tree: this has a class_name, and tools compile those before the autoloads exist)
		var game := body.get_node_or_null("/root/Game")
		var riding: bool = game != null and bool(game.get("riding"))
		if body.is_on_floor() and flat < 0.5 and not riding:
			return "full"
	return "upper"


func _process_modification_with_delta(delta: float) -> void:
	if current == "" or _clip == null:
		return
	var skel := get_skeleton()
	if skel == null:
		return
	time += delta * _speed
	var length := _clip.length
	if _hold:
		time = fmod(time, length) if length > 0.0 else 0.0
	# Ease in at the start, out at the end (or when told to stop)
	if _stopping:
		weight = move_toward(weight, 0.0, delta / _fade_out)
	elif not _hold and time >= length - _fade_out * _speed:
		weight = clampf((length - time) / maxf(_fade_out * _speed, 0.001), 0.0, 1.0)
	else:
		weight = move_toward(weight, 1.0, delta / maxf(_fade_in, 0.001))
	if (not _hold and time >= length) or (_stopping and weight <= 0.0):
		current = ""
		weight = 0.0
		_clip = null
		_mask = "auto"                  # back to the default, so asking which half a clip would take reads true again
		return
	var mask := _mask_now()
	var t := minf(time, length)
	posed = 0
	for tr in _tracks:
		if mask == "upper" and not tr[3]:
			continue
		if mask == "arms" and not tr[4]:
			continue
		if tr[2]:
			if mask == "full":
				var p := _clip.position_track_interpolate(tr[0], t)
				skel.set_bone_pose_position(tr[1], skel.get_bone_pose_position(tr[1]).lerp(p, weight))
		else:
			var q := _clip.rotation_track_interpolate(tr[0], t)
			skel.set_bone_pose_rotation(tr[1], skel.get_bone_pose_rotation(tr[1]).slerp(q, weight))
			posed += 1
