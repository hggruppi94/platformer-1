extends Node

# The hero's melee, two styles on one Melee button (Hayden, 3 Dec 2026: "maybe some melee attacks", then picked the
# Pillow Bonker and "I want the Kung fu moves too"):
#   - TAP Melee: kung-fu. Jab, cross, spin kick.
#   - HOLD it a moment (HOLD seconds): the Pillow Bonker. A big squashy pillow comes out into her right hand: bop,
#     bop, SPIN.
# Kid-safe like the gadgets: nothing gets hurt. Gloops go dizzy with the first hits and pop on the next, Crocodillos
# flip, and a big Gloop takes a couple more (every hit goes through Arsenal.hit(), the same as a gadget's). Free, no
# ammo, on foot only.
#
# The Melee button is G on the keyboard. On a controller it shares B with Interact: when there's something to use or
# someone to talk to in reach, B does that; otherwise B is Melee (checked a moment later, so whatever Interact opened
# gets the press first). Pressing it again in the back half of a hit carries on into the next one; leave it and the
# combo ends. Each hit is one of her action clips (scripts/action_layer.gd), and the last hit of each style turns her
# whole body once round. A hit lands partway through its swing ("at"), on every enemy in front of her within reach
# (the spins: all round her).
#
# Read for ideas, nothing copied: Snaiel/Godot4ThirdPersonCombatPrototype (MIT): attacks as a short list of data
# (clip, timing, damage), a buffered next attack, and a forward nudge with each swing.
#
# (No class_name: tools run with --script compile class_name scripts before the autoloads exist, and this uses them.)

const HOLD := 0.25                        # seconds Melee is held before it's the pillow, not kung-fu
# clip, seconds it takes, when it lands (fraction), power, reach (m), round her (a spin), forward nudge (m/s)
const KUNG_FU := [
	{"clip": "punch_jab", "time": 0.34, "at": 0.45, "power": 1, "reach": 1.3, "round": false, "nudge": 2.0},
	{"clip": "punch_cross", "time": 0.38, "at": 0.45, "power": 1, "reach": 1.4, "round": false, "nudge": 2.5},
	{"clip": "spin_kick", "time": 0.6, "at": 0.45, "power": 2, "reach": 1.9, "round": true, "nudge": 1.0,
		"mask": "full"},
]
const PILLOW := [
	# clip, seconds it takes, when it lands (fraction), power, reach (m), round her (the spin), forward nudge (m/s)
	{"clip": "swing", "time": 0.42, "at": 0.45, "power": 1, "reach": 1.5, "round": false, "nudge": 2.5},
	{"clip": "punch_cross", "time": 0.38, "at": 0.45, "power": 1, "reach": 1.6, "round": false, "nudge": 3.0},
	{"clip": "swing", "time": 0.55, "at": 0.5, "power": 2, "reach": 2.1, "round": true, "nudge": 1.5},
]
const BUFFER_FROM := 0.4                  # a press after this much of a hit queues the next one
const ARC := 0.25                         # how far round to the side a front hit reaches (dot with her facing)
const SHOW_AFTER := 0.35                  # seconds the pillow stays in her hand after the last hit

var player: CharacterBody3D
var style := ""                          # "kung_fu" or "pillow" while a combo's going (tests read it)
var step := -1                            # which hit is going (0..2), -1 when none (tests read it)
var hits_landed := 0                      # enemies bonked since the game started (tests read it)
var _t := 0.0                             # seconds into this hit
var _landed := false                      # this hit's already landed
var _queued := false                      # the next hit's been asked for
var _held := -1.0                         # seconds Melee's been held for a new combo (-1: not pressed)
var _hide := 0.0
var _pillow: Node3D
var _spin_from := 0.0


func setup(p: CharacterBody3D) -> void:
	player = p
	_pillow = build_pillow()
	_pillow.top_level = true
	_pillow.visible = false
	add_child(_pillow)


func can_bonk() -> bool:
	if player == null or player.input_locked or player.carried or Game.riding:
		return false
	if player.has_method("is_swimming") and player.is_swimming():
		return false
	if Dialogue.is_active() or get_tree().paused or Creator.is_open() or PlayerMenu.is_open() or Shop.is_open():
		return false
	var spray = player.get("spray")
	if spray and spray.get("active") == true:
		return false
	return true


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var has := InputMap.has_action("melee")
	if has and Input.is_action_just_pressed("melee"):
		if step >= 0:
			if _t >= float(_hits()[step].time) * BUFFER_FROM:
				_queued = true
		else:
			_held = 0.0
	if _held >= 0.0:
		_held += delta
		var down := has and Input.is_action_pressed("melee")
		# Let go quickly: kung-fu. Held long enough: the pillow. (A shared button, B: only if the press didn't open
		# something or start a game: Interact gets it first.)
		if not down or _held >= HOLD:
			var pillow := down
			_held = -1.0
			if can_bonk() and not _interact_took_it():
				begin("pillow" if pillow else "kung_fu")
	if step >= 0:
		_tick(delta)
	elif _hide > 0.0:
		_hide -= delta
		if _hide <= 0.0:
			_pillow.visible = false
	if _pillow.visible:
		_hold_pillow()


func _interact_took_it() -> bool:
	# On a controller Melee and Interact are both B. Anything Interact would have done wins.
	if not Settings.pad_bindings.get("melee", -1) == Settings.pad_bindings.get("interact", -2):
		return false
	if Settings.last_device != "pad":
		return false
	if Dialogue.get("_nearest") != null and is_instance_valid(Dialogue.get("_nearest")):
		return true
	return Sports.state == Sports.State.PLAYING


func begin(which: String) -> void:
	# Starts a combo in a style ("kung_fu" or "pillow") from its first hit (tests call this too)
	style = which
	_start(0)


func _hits() -> Array:
	return PILLOW if style == "pillow" else KUNG_FU


func _start(k: int) -> void:
	step = k
	_t = 0.0
	_landed = false
	_queued = false
	var hit: Dictionary = _hits()[k]
	_pillow.visible = style == "pillow"
	_hide = 0.0
	player.call("act", str(hit.clip), {"length": float(hit.time), "mask": str(hit.get("mask", "upper")), "fade_in": 0.04,
		"fade_out": 0.08})
	Audio.play("swish", -5.0 if style == "pillow" else -8.0, 0.15)
	if hit.round:
		_spin_from = (player.get("tumble") as Node3D).rotation.y
	var fwd: Vector3 = player.call("facing_dir")
	if player.is_on_floor():
		player.velocity += Vector3(fwd.x, 0.0, fwd.z).normalized() * float(hit.nudge)


func _tick(delta: float) -> void:
	_t += delta
	var hits := _hits()
	var hit: Dictionary = hits[step]
	var time := float(hit.time)
	if hit.round:
		# The spin: her whole body turns once round (the model's pivot, not her heading), eased
		var f := clampf(_t / time, 0.0, 1.0)
		(player.get("tumble") as Node3D).rotation.y = _spin_from + TAU * f * f * (3.0 - 2.0 * f)
	if not _landed and _t >= time * float(hit.at):
		_landed = true
		_land(hit)
	if _t >= time:
		if hit.round:
			(player.get("tumble") as Node3D).rotation.y = 0.0
		if _queued and step + 1 < hits.size():
			_start(step + 1)
		else:
			step = -1
			_hide = SHOW_AFTER if style == "pillow" else 0.0
			if style != "pillow":
				_pillow.visible = false
			style = ""


func _land(hit: Dictionary) -> void:
	# Every enemy in reach (in front of her, or all round for the spin) gets a soft bonk
	var at := player.global_position
	var fwd: Vector3 = player.call("facing_dir")
	fwd.y = 0.0
	fwd = fwd.normalized()
	var reach := float(hit.reach)
	var any := false
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e is Node3D or not is_instance_valid(e) or e.get("defeated") == true:
			continue
		var to: Vector3 = (e as Node3D).global_position - at
		to.y = 0.0
		if to.length() > reach or absf((e as Node3D).global_position.y - at.y) > 1.8:
			continue
		if not hit.round and to.length() > 0.3 and to.normalized().dot(fwd) < ARC:
			continue
		var dir := to.normalized() if to.length() > 0.01 else fwd
		var what: String = Arsenal.hit(e, int(hit.power), dir, "pillow" if style == "pillow" else "kung_fu")
		if what != "miss":
			any = true
			hits_landed += 1
			# Feathers for the pillow, little gold stars for kung-fu
			Juice.burst(get_tree().current_scene if get_tree().current_scene else player.get_parent(),
				(e as Node3D).global_position + Vector3(0, 0.6, 0),
				Color(1.0, 0.97, 1.0, 0.9) if style == "pillow" else Color(1.0, 0.85, 0.35, 0.9), 10, 0.05, 2.0, 0.5)
	if any:
		Audio.play("boing" if style == "pillow" else "stomp", -3.0, 0.15)
		Juice.hitstop(0.06 if hit.round else 0.04)
		Juice.rumble(0.3, 0.08)
		if style == "pillow":
			Juice.squash(_pillow, 0.35, 0.18)
		if hit.round:
			Juice.shake(0.1)


func _hold_pillow() -> void:
	# The pillow sits in her right hand, long side along her forearm so the swipes swing it
	var actions = player.get("actions")
	if actions == null or not is_instance_valid(actions):
		_pillow.global_position = player.global_position + Vector3(0, 0.8, 0)
		return
	var skel := (actions as Node).get_parent() as Skeleton3D
	var hand := skel.find_bone("hand.R")
	var fa := skel.find_bone("forearm.R")
	if hand < 0 or fa < 0:
		return
	var hg := skel.global_transform * skel.get_bone_global_pose(hand)
	var fg := skel.global_transform * skel.get_bone_global_pose(fa)
	var along := (hg.origin - fg.origin)
	if along.length() < 0.001:
		return
	along = along.normalized()
	var up := Vector3.UP if absf(along.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var b := Basis.looking_at(along, up)
	var s := clampf(hg.basis.get_scale().x, 0.6, 1.6)
	_pillow.global_transform = Transform3D(b.scaled(Vector3.ONE * s), hg.origin + along * 0.28)


static func build_pillow() -> Node3D:
	# A plump lilac pillow with a gold star stitched on, built like the Star Popper's toy: soft shapes in code.
	# Long side along -Z (where the hand points).
	var root := Node3D.new()
	root.name = "Pillow"
	var soft := StandardMaterial3D.new()
	soft.albedo_color = Color(0.82, 0.72, 0.98)
	soft.roughness = 0.9
	soft.rim_enabled = true
	soft.rim = 0.35
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 24
	sphere.rings = 12
	body.mesh = sphere
	body.material_override = soft
	body.scale = Vector3(0.34, 0.14, 0.5)
	root.add_child(body)
	# Four puffy corners
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var c := MeshInstance3D.new()
			var cs := SphereMesh.new()
			cs.radius = 0.06
			cs.height = 0.12
			c.mesh = cs
			c.material_override = soft
			c.position = Vector3(0.13 * cx, 0.0, 0.2 * cz)
			c.scale = Vector3(1.0, 0.7, 1.0)
			root.add_child(c)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.84, 0.35)
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.75, 0.3)
	gold.emission_energy_multiplier = 0.4
	for side in [1.0, -1.0]:
		var star := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.1, 0.1, 0.012)
		star.mesh = pm
		star.material_override = gold
		star.position = Vector3(0, 0.068 * side, 0)
		star.rotation = Vector3(PI / 2.0 * side, 0, 0)
		root.add_child(star)
	return root
