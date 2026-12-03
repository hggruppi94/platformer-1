extends SceneTree

# Makes the hero's ACTION clips (the one-off moves: throwing, kicking, the roll, getting hurt, waving, using things,
# casting Make, the flip's tuck, hanging from a zipline...) and saves them as one AnimationLibrary,
# res://models/characters/hero_actions.tres. scripts/action_layer.gd plays them over whatever the body's own
# AnimationPlayer is doing (idle, run, jump...), the whole body when standing still and only the top half on the move.
#
#   godot --headless --path "Godot Project/my-world" --script res://tools/make_action_clips.gd [-- <body.glb>]
#
# Two kinds of clip:
#
# - RETARGETED from Quaternius' Universal Animation Library (CC0, source_art/animations/quaternius_ual/), the same
#   library the hero body rework uses for its walking and running, so everything moves in one style. That rig is a
#   grown-up Rigify one (DEF-upper_arm.L...) in a T-pose; ours is the kids' char_kit rig (upper_arm.L...) standing
#   with its arms down. Each of our bones is first turned so it points the way theirs does at rest (as if our kid
#   stood in their T-pose), then given the same turn, in the skeleton's space, that their bone makes in the clip.
#   Their in-between bones (neck, shoulders, the third spine bone) don't matter: every bone's turn is taken in the
#   skeleton's space, so ours lands where theirs does. The hips' sway is scaled down to our height.
# - HAND-MADE here as a few key poses, for the moves that library doesn't have (throw, kick, the hoop shot, wave,
#   cheer, the flip's tuck, hanging, checking the watch). Poses are written the way tools/build_hero_bodies.py writes
#   the jump: each bone turned about Blender's world axes (BX, BY, BZ below) relative to its parent, and eased
#   between keys.
#
# The clips only hold bone names, so they fit any body built on the char_kit rig: today's human_girl / human_boy,
# the friends' AI bodies, and the new master hero body (re-run this with that body's .glb when it lands, so the
# library clips are fitted to its own bone lengths).

const UAL := "../../source_art/animations/quaternius_ual/AnimationLibrary_Godot_Standard.gltf"   # from the project folder
const BODY := "res://models/characters/human_boy.glb"
const OUT := "res://models/characters/hero_actions.tres"
const FPS := 30.0

# Blender's world axes in Godot's (Blender's Y points away from the camera, its Z up)
const BX := Vector3(1, 0, 0)
const BY := Vector3(0, 0, -1)
const BZ := Vector3(0, 1, 0)

# Ours -> theirs
const MAP := {
	"hips": "DEF-hips", "spine": "DEF-spine.001", "chest": "DEF-spine.003", "head": "DEF-head",
	"upper_arm.L": "DEF-upper_arm.L", "forearm.L": "DEF-forearm.L", "hand.L": "DEF-hand.L",
	"upper_arm.R": "DEF-upper_arm.R", "forearm.R": "DEF-forearm.R", "hand.R": "DEF-hand.R",
	"thigh.L": "DEF-thigh.L", "shin.L": "DEF-shin.L", "foot.L": "DEF-foot.L",
	"thigh.R": "DEF-thigh.R", "shin.R": "DEF-shin.R", "foot.R": "DEF-foot.R",
}
# Which way each bone points at rest, to line ours up with theirs: [our child, their child]. A bone with no child
# here (head, hands, feet) is lined up the same way as the bone named instead.
const AIM := {
	"hips": ["spine", "DEF-spine.001"], "spine": ["chest", "DEF-spine.003"], "chest": ["head", "DEF-head"],
	"upper_arm.L": ["forearm.L", "DEF-forearm.L"], "forearm.L": ["hand.L", "DEF-hand.L"],
	"upper_arm.R": ["forearm.R", "DEF-forearm.R"], "forearm.R": ["hand.R", "DEF-hand.R"],
	"thigh.L": ["shin.L", "DEF-shin.L"], "shin.L": ["foot.L", "DEF-foot.L"],
	"thigh.R": ["shin.R", "DEF-shin.R"], "shin.R": ["foot.R", "DEF-foot.R"],
}
const AIM_LIKE := {"head": "", "hand.L": "forearm.L", "hand.R": "forearm.R", "foot.L": "shin.L", "foot.R": "shin.R"}

# Our name -> [their clip, first second, last second (-1: to the end)]
const RETARGET := {
	"roll": ["Roll", 0.0, -1.0],
	"hurt": ["Hit_Chest", 0.0, -1.0],
	"hurt_head": ["Hit_Head", 0.0, -1.0],
	"interact": ["Interact", 0.0, -1.0],
	"pickup": ["PickUp_Table", 0.0, -1.0],
	"shoot": ["Pistol_Shoot", 0.0, -1.0],
	"cast": ["Spell_Simple_Shoot", 0.0, -1.0],
	"punch_jab": ["Punch_Jab", 0.0, -1.0],
	"punch_cross": ["Punch_Cross", 0.0, -1.0],
	"swing": ["Sword_Attack", 0.0, -1.0],
}

var _body: Skeleton3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var body_path := args[0] if args.size() > 0 else BODY
	_body = _skeleton(_open(body_path))
	var ual_root := _open(ProjectSettings.globalize_path("res://").path_join(UAL).simplify_path())
	var ual := _skeleton(ual_root)
	var ual_anims := ual_root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var lib := AnimationLibrary.new()
	for our in RETARGET:
		var spec: Array = RETARGET[our]
		lib.add_animation(our, _retarget(ual, ual_anims.get_animation(spec[0]), spec[1], spec[2]))
	var made := _hand_made()
	for our in made:
		lib.add_animation(our, _keyed(made[our]))
	var err := ResourceSaver.save(lib, OUT)
	print("Saved %d clips to %s (%s)" % [lib.get_animation_list().size(), OUT, error_string(err)])
	for n in lib.get_animation_list():
		print("  %-12s %.2f s" % [n, lib.get_animation(n).length])
	quit(0 if err == OK else 1)


func _open(path: String) -> Node:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("Can't open " + path)
		quit(1)
	return doc.generate_scene(state)


func _skeleton(root: Node) -> Skeleton3D:
	return root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


# ----------------------------------------------------------------------------- skeleton maths (rotations only)
func _rest_globals(sk: Skeleton3D) -> Dictionary:
	# Each bone's resting turn in the skeleton's space, and where its head sits
	var rot := {}
	var pos := {}
	for b in sk.get_bone_count():
		var p := sk.get_bone_parent(b)
		var r := sk.get_bone_rest(b)
		var q := r.basis.get_rotation_quaternion()
		rot[b] = (rot[p] * q) if p >= 0 else q
		pos[b] = (pos[p] + rot[p] * r.origin) if p >= 0 else r.origin
	return {"rot": rot, "pos": pos}


func _aligns(ual: Skeleton3D, ual_rest: Dictionary, body_rest: Dictionary) -> Dictionary:
	# The turn that points each of our bones the way theirs points at rest
	var out := {}
	for ours in AIM:
		var pair: Array = AIM[ours]
		var a: Vector3 = body_rest.pos[_body.find_bone(pair[0])] - body_rest.pos[_body.find_bone(ours)]
		var b: Vector3 = ual_rest.pos[ual.find_bone(pair[1])] - ual_rest.pos[ual.find_bone(MAP[ours])]
		out[ours] = Quaternion(a.normalized(), b.normalized())
	for ours in AIM_LIKE:
		out[ours] = out[AIM_LIKE[ours]] if AIM_LIKE[ours] != "" else Quaternion()
	return out


func _retarget(ual: Skeleton3D, clip: Animation, from: float, to: float) -> Animation:
	var ual_rest := _rest_globals(ual)
	var body_rest := _rest_globals(_body)
	var align := _aligns(ual, ual_rest, body_rest)
	if to < 0.0:
		to = clip.length
	# Their tracks by bone
	var rot_track := {}
	var pos_track := {}
	for t in clip.get_track_count():
		var bone := ual.find_bone(str(clip.track_get_path(t)).get_slice(":", 1))
		if bone < 0:
			continue
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_track[bone] = t
		elif clip.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pos_track[bone] = t
	var their_hips := ual.find_bone("DEF-hips")
	var our_hips := _body.find_bone("hips")
	var height_ratio: float = body_rest.pos[our_hips].y / maxf(ual_rest.pos[their_hips].y, 0.01)
	var out := Animation.new()
	out.length = to - from
	var tracks := _tracks(out)
	var frames := int(ceil((to - from) * FPS))
	for f in frames + 1:
		var time := minf(from + f / FPS, to)
		# Their pose at this moment, in the skeleton's space
		var g := {}
		var hips_at := Vector3.ZERO
		for b in ual.get_bone_count():
			var p := ual.get_bone_parent(b)
			var r := ual.get_bone_rest(b)
			var q: Quaternion = clip.rotation_track_interpolate(rot_track[b], time) if rot_track.has(b) \
				else r.basis.get_rotation_quaternion()
			g[b] = (g[p] * q) if p >= 0 else q
			if b == their_hips:
				var o: Vector3 = clip.position_track_interpolate(pos_track[b], time) if pos_track.has(b) else r.origin
				hips_at = ((g[p] * o) if p >= 0 else o) + (ual_rest.pos[p] if p >= 0 else Vector3.ZERO)
		# Ours: their turn from rest, on our bone lined up with theirs
		var ours := {}
		for b in _body.get_bone_count():
			var name := _body.get_bone_name(b)
			var p := _body.get_bone_parent(b)
			if MAP.has(name):
				var tb := ual.find_bone(MAP[name])
				ours[b] = g[tb] * (ual_rest.rot[tb] as Quaternion).inverse() * align[name] * body_rest.rot[b]
			else:
				ours[b] = (ours[p] * _body.get_bone_rest(b).basis.get_rotation_quaternion()) if p >= 0 \
					else _body.get_bone_rest(b).basis.get_rotation_quaternion()
			if not tracks.has(name):
				continue
			var local: Quaternion = ((ours[p] as Quaternion).inverse() * ours[b]) if p >= 0 else ours[b]
			out.rotation_track_insert_key(tracks[name], f / FPS, local.normalized())
		# The hips bob, dip and sway as theirs do, scaled to our size
		var moved: Vector3 = (hips_at - ual_rest.pos[their_hips]) * height_ratio
		var hp := _body.get_bone_parent(our_hips)
		var into_parent: Quaternion = (ours[hp] as Quaternion).inverse() if hp >= 0 else Quaternion()
		out.position_track_insert_key(tracks["@hips_pos"], f / FPS,
			_body.get_bone_rest(our_hips).origin + into_parent * moved)
	return out


func _tracks(anim: Animation) -> Dictionary:
	# One turn track per mapped bone, plus the hips' position. The paths name the bone only: ActionLayer reads them
	# by bone name, whatever the body's skeleton node is called.
	var tracks := {}
	for name in MAP:
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("Skeleton3D:" + name))
		tracks[name] = t
	var hp := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hp, NodePath("Skeleton3D:hips"))
	tracks["@hips_pos"] = hp
	return tracks


# ----------------------------------------------------------------------------- hand-made clips
func _keyed(spec: Dictionary) -> Animation:
	# Key poses eased into one another (smoothstep), sampled at FPS so ActionLayer's straight blends stay smooth
	var keys: Array = spec.keys
	var out := Animation.new()
	out.length = float(keys[-1][0])
	out.loop_mode = Animation.LOOP_LINEAR if spec.get("loop", false) else Animation.LOOP_NONE
	var tracks := _tracks(out)
	var rest := _rest_globals(_body)
	var frames := int(ceil(out.length * FPS))
	for f in frames + 1:
		var time := minf(f / FPS, out.length)
		var k := 0
		while k < keys.size() - 2 and time > float(keys[k + 1][0]):
			k += 1
		var a: Array = keys[k]
		var b: Array = keys[mini(k + 1, keys.size() - 1)]
		var span := maxf(float(b[0]) - float(a[0]), 0.0001)
		var w := clampf((time - float(a[0])) / span, 0.0, 1.0)
		w = w * w * (3.0 - 2.0 * w)
		_pose_key(out, tracks, rest, a, b, w, f / FPS)
	return out


func _pose_key(anim: Animation, tracks: Dictionary, rest: Dictionary, a: Array, b: Array, w: float, at: float) -> void:
	# One sampled frame between key poses a and b. As in char_kit's Pose: a bone's turn about the world axes is
	# applied after its parent's, then the bone's own rest turn on top.
	var delta := {}
	var glob := {}
	for bi in _body.get_bone_count():
		var name := _body.get_bone_name(bi)
		var p := _body.get_bone_parent(bi)
		var qa := _rel((a[1] as Dictionary).get(name, []))
		var qb := _rel((b[1] as Dictionary).get(name, []))
		var rel := qa.slerp(qb, w)
		delta[bi] = (delta[p] * rel) if p >= 0 else rel
		glob[bi] = delta[bi] * rest.rot[bi]
		if tracks.has(name):
			var local: Quaternion = ((glob[p] as Quaternion).inverse() * glob[bi]) if p >= 0 else glob[bi]
			anim.rotation_track_insert_key(tracks[name], at, local.normalized())
	var hips := _body.find_bone("hips")
	var off: Vector3 = (a[2] if a.size() > 2 else Vector3.ZERO).lerp(b[2] if b.size() > 2 else Vector3.ZERO, w)
	anim.position_track_insert_key(tracks["@hips_pos"], at, _body.get_bone_rest(hips).origin + off)


func _rel(rots: Array) -> Quaternion:
	# Like char_kit.rot(): each turn after the one before, about the world's axes
	var q := Quaternion()
	for r in rots:
		q = Quaternion(r[0], r[1]) * q
	return q


func _hand_made() -> Dictionary:
	# Signs, as in build_hero_bodies.py: thigh/upper arm about BX negative swings forward (positive back); shin
	# about BX positive bends the knee; forearm about BX negative bends the elbow; spine about BX positive leans
	# forward; head about BX negative looks up; upper_arm.L about BY negative lifts it out to the side (.R
	# positive); spine about BZ positive turns towards her left. Hips offsets are in metres, Godot's axes.
	var stand := {}
	var clips := {}

	# Throwing a ball or a gadget overarm with the right hand: wind back, step in, let go at 0.28 s, follow through
	clips["throw"] = {"keys": [
		[0.0, stand],
		[0.18, {"spine": [[BZ, -0.45], [BX, -0.12]], "chest": [[BZ, -0.25]], "head": [[BZ, 0.5]],
			"upper_arm.R": [[BX, 2.5], [BY, 0.4]], "forearm.R": [[BX, -1.5]],
			"upper_arm.L": [[BX, -1.2], [BY, -0.3]], "forearm.L": [[BX, -0.4]],
			"thigh.L": [[BX, -0.35]], "shin.L": [[BX, 0.35]], "thigh.R": [[BX, 0.2]], "shin.R": [[BX, 0.2]]},
			Vector3(0, -0.03, -0.02)],
		[0.28, {"spine": [[BZ, 0.1], [BX, 0.1]], "chest": [[BZ, 0.1]], "head": [[BZ, 0.1]],
			"upper_arm.R": [[BX, -2.3], [BY, 0.2]], "forearm.R": [[BX, -0.2]],
			"upper_arm.L": [[BX, -0.6], [BY, -0.4]], "forearm.L": [[BX, -0.6]],
			"thigh.L": [[BX, -0.45]], "shin.L": [[BX, 0.4]], "thigh.R": [[BX, 0.3]], "shin.R": [[BX, 0.1]]},
			Vector3(0, -0.05, 0.04)],
		[0.42, {"spine": [[BZ, 0.45], [BX, 0.35]], "chest": [[BZ, 0.2]], "head": [[BX, -0.15]],
			"upper_arm.R": [[BX, -0.9], [BY, -0.2]], "forearm.R": [[BX, -0.5]],
			"upper_arm.L": [[BX, 0.3], [BY, -0.3]], "forearm.L": [[BX, -0.5]],
			"thigh.L": [[BX, -0.5]], "shin.L": [[BX, 0.55]], "thigh.R": [[BX, 0.35]], "shin.R": [[BX, 0.3]]},
			Vector3(0, -0.07, 0.06)],
		[0.75, stand]]}

	# Throwing a hoop shot with both hands: dip, then jump-stretch up and flick it off the fingertips
	clips["shoot_hoop"] = {"keys": [
		[0.0, stand],
		[0.22, {"thigh.L": [[BX, -0.6]], "thigh.R": [[BX, -0.6]], "shin.L": [[BX, 1.0]], "shin.R": [[BX, 1.0]],
			"foot.L": [[BX, -0.4]], "foot.R": [[BX, -0.4]], "spine": [[BX, 0.2]],
			"upper_arm.L": [[BX, -1.1], [BY, 0.25]], "upper_arm.R": [[BX, -1.1], [BY, -0.25]],
			"forearm.L": [[BX, -1.7]], "forearm.R": [[BX, -1.7]], "head": [[BX, -0.2]]},
			Vector3(0, -0.1, 0)],
		[0.4, {"spine": [[BX, -0.08]], "foot.L": [[BX, 0.35]], "foot.R": [[BX, 0.35]],
			"upper_arm.L": [[BX, -2.6], [BY, 0.2]], "upper_arm.R": [[BX, -2.6], [BY, -0.2]],
			"forearm.L": [[BX, -0.3]], "forearm.R": [[BX, -0.3]], "head": [[BX, -0.3]]},
			Vector3(0, 0.04, 0)],
		[0.6, {"upper_arm.L": [[BX, -2.4], [BY, 0.2]], "upper_arm.R": [[BX, -2.4], [BY, -0.2]],
			"forearm.L": [[BX, -0.6]], "forearm.R": [[BX, -0.6]], "head": [[BX, -0.25]]}],
		[0.9, stand]]}

	# Kicking a ball with the right foot: leg back, arms out, swing through and up, lean back for balance
	clips["kick"] = {"keys": [
		[0.0, stand],
		[0.2, {"thigh.R": [[BX, 0.65]], "shin.R": [[BX, 1.1]], "thigh.L": [[BX, -0.15]], "shin.L": [[BX, 0.3]],
			"spine": [[BX, 0.1], [BZ, -0.15]], "upper_arm.L": [[BY, -0.8], [BX, -0.3]],
			"upper_arm.R": [[BY, 0.7], [BX, 0.4]], "head": [[BX, 0.2]]},
			Vector3(0, -0.04, 0)],
		[0.32, {"thigh.R": [[BX, -1.25]], "shin.R": [[BX, 0.15]], "foot.R": [[BX, 0.4]],
			"thigh.L": [[BX, 0.05]], "shin.L": [[BX, 0.2]], "spine": [[BX, -0.25], [BZ, 0.15]],
			"upper_arm.L": [[BY, -0.7], [BX, -0.7]], "upper_arm.R": [[BY, 0.6], [BX, 0.6]], "head": [[BX, 0.15]]},
			Vector3(0, -0.03, -0.03)],
		[0.48, {"thigh.R": [[BX, -0.9]], "shin.R": [[BX, 0.45]], "thigh.L": [[BX, 0.0]], "shin.L": [[BX, 0.2]],
			"spine": [[BX, -0.15]], "upper_arm.L": [[BY, -0.5]], "upper_arm.R": [[BY, 0.5]]},
			Vector3(0, -0.02, 0)],
		[0.8, stand]]}

	# A big friendly wave with the right hand, three times
	var wave := []
	wave.append([0.0, stand])
	for i in 4:
		var sway := 0.35 if i % 2 == 0 else -0.35
		wave.append([0.25 + i * 0.22, {"upper_arm.R": [[BY, 2.25], [BX, -0.25]], "forearm.R": [[BY, 0.5 + sway]],
			"head": [[BZ, 0.12], [BX, -0.08]], "spine": [[BZ, 0.08]]}])
	wave.append([1.45, stand])
	clips["wave"] = {"keys": wave}

	# Cheering: both arms punched up twice with a little hop
	var up := {"upper_arm.L": [[BY, -2.5]], "upper_arm.R": [[BY, 2.5]], "forearm.L": [[BY, 0.3]],
		"forearm.R": [[BY, -0.3]], "head": [[BX, -0.25]], "spine": [[BX, -0.08]]}
	var mid := {"upper_arm.L": [[BY, -1.7], [BX, -0.3]], "upper_arm.R": [[BY, 1.7], [BX, -0.3]],
		"forearm.L": [[BX, -1.4]], "forearm.R": [[BX, -1.4]], "thigh.L": [[BX, -0.35]], "thigh.R": [[BX, -0.35]],
		"shin.L": [[BX, 0.6]], "shin.R": [[BX, 0.6]], "foot.L": [[BX, -0.25]], "foot.R": [[BX, -0.25]]}
	clips["cheer"] = {"keys": [[0.0, stand], [0.15, mid, Vector3(0, -0.06, 0)], [0.32, up, Vector3(0, 0.06, 0)],
		[0.5, mid, Vector3(0, -0.06, 0)], [0.68, up, Vector3(0, 0.06, 0)], [0.9, up], [1.2, stand]]}

	# Curled up tight for the double jump's front flip (the player script turns the whole body round)
	var ball := {"thigh.L": [[BX, -1.7]], "thigh.R": [[BX, -1.7]], "shin.L": [[BX, 2.1]], "shin.R": [[BX, 2.1]],
		"spine": [[BX, 0.45]], "chest": [[BX, 0.2]], "head": [[BX, 0.35]],
		"upper_arm.L": [[BX, -1.0], [BY, 0.2]], "upper_arm.R": [[BX, -1.0], [BY, -0.2]],
		"forearm.L": [[BX, -1.3]], "forearm.R": [[BX, -1.3]]}
	clips["tuck"] = {"keys": [[0.0, stand], [0.1, ball, Vector3(0, 0.1, 0)], [0.3, ball, Vector3(0, 0.1, 0)],
		[0.42, stand]]}

	# Hanging from a zipline's handle by both hands, legs swinging a little (it loops)
	var hang_a := {"upper_arm.L": [[BY, -2.3], [BX, -0.3]], "upper_arm.R": [[BY, 2.3], [BX, -0.3]],
		"forearm.L": [[BY, 0.25]], "forearm.R": [[BY, -0.25]], "head": [[BX, -0.15]],
		"thigh.L": [[BX, -0.45]], "thigh.R": [[BX, -0.2]], "shin.L": [[BX, 0.5]], "shin.R": [[BX, 0.35]]}
	var hang_b := hang_a.duplicate()
	hang_b["thigh.L"] = [[BX, -0.2]]
	hang_b["thigh.R"] = [[BX, -0.45]]
	hang_b["shin.L"] = [[BX, 0.35]]
	hang_b["shin.R"] = [[BX, 0.5]]
	clips["hang"] = {"loop": true, "keys": [[0.0, hang_a], [0.8, hang_b], [1.6, hang_a]]}

	# A kung-fu spin kick: chamber the right knee, then the leg shoots out sideways at hip height while the player
	# script turns her whole body once round (scripts/melee.gd); fists up on guard
	var guard := {"upper_arm.L": [[BX, -0.8], [BY, 0.2]], "upper_arm.R": [[BX, -0.8], [BY, -0.2]],
		"forearm.L": [[BX, -1.7]], "forearm.R": [[BX, -1.7]]}
	var chamber := guard.duplicate()
	chamber.merge({"thigh.R": [[BX, -1.2]], "shin.R": [[BX, 1.6]], "thigh.L": [[BX, -0.1]], "shin.L": [[BX, 0.25]]})
	var out := guard.duplicate()
	out.merge({"thigh.R": [[BY, 1.35], [BX, -0.2]], "shin.R": [[BX, 0.1]], "foot.R": [[BX, 0.5]],
		"thigh.L": [[BX, -0.05]], "shin.L": [[BX, 0.2]], "spine": [[BY, -0.35]], "head": [[BY, 0.25]]})
	clips["spin_kick"] = {"keys": [[0.0, stand], [0.15, chamber, Vector3(0, -0.03, 0)], [0.3, out, Vector3(0, 0.02, 0)],
		[0.45, out, Vector3(0, 0.02, 0)], [0.6, chamber], [0.75, stand]]}

	# Lifting the left wrist to look at the watch
	var look := {"upper_arm.L": [[BX, -0.75], [BY, 0.15]], "forearm.L": [[BX, -1.6], [BZ, -0.7]],
		"head": [[BX, 0.4], [BZ, 0.25]], "spine": [[BZ, 0.1]]}
	clips["watch"] = {"keys": [[0.0, stand], [0.25, look], [1.1, look], [1.4, stand]]}
	return clips
