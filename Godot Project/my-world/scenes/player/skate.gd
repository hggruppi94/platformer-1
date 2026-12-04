class_name Skate
extends Node

# Riding: Tony Hawk-style arcade skating for whoever is on the ride: Nina on her board, or a friend on theirs (Dash's
# BMX, Rex's paw skates... picked at a skate park's Skaters' Corner). The player (scenes/player/player.gd) hands its
# whole physics step over to this while Game.riding is on. How each ride feels (speeds, ollie height, spin speed,
# balance, gliding) and its tricks come from scripts/rides.gd; what it looks like from scenes/player/ride_kit.gd.
#
#   Rolling: push by steering the way you're going, carve by steering to the side, pull back to brake. Slopes and
#            ramps really pull on you, so you can pump a halfpipe.
#   Ollie:   hold Jump to crouch, let go to pop (a longer hold pops higher).
#   Air:     left and right spin. Land facing the way you're going (or straight backwards) to ride away; land
#            sideways and she bails. Landing backwards she rolls on the same way, turns round on the board to
#            face forward (the camera doesn't move), and the board stays back end first (no snapping back) until a spin lands her the right way round again, she bails, or she hops off. Going straight up off a steep ramp is a vert air: she turns round by herself
#            and comes back down onto the ramp.
#   Grind:   press (or hold) Grind near a rail or a ledge edge to lock on. Keep the balance needle in the middle with
#            left and right, Jump to pop off. Rails sloping down speed you up.
#   Bail:    a silly tumble (no damage), stars round her head, and she hops back on.
#   Tricks:  in the air, Flip + a direction flips the board, Grab + a direction (held) grabs it, Flip and Grab together
#            with a full special meter does her special. Grind + a direction picks the grind. On the ground, forward
#            then back quickly starts a manual (back then forward, a nose manual), balanced with forward and back.
#            Scoring and combos: scenes/player/skate_tricks.gd.
#   Assist:  Settings.skate_assist picks how forgiving it is (ASSIST): Relaxed and Normal give a wider landing,
#            finish a flip that's nearly done, slip off a rail or out of a manual instead of falling, keep some or all
#            of the combo in a bail, and get her back up sooner. Pro is the strict rules.
#   Hover:   hover rides ("hover" in scripts/rides.gd: the Overboard, the Hover Bike, the Saucer) float on water
#            (scripts/water.gd) instead of wading through it, and race goo can't slow them.
#   Flight:  rocket rides ("flight": the Rocket Board and the Rocket Bike) fly. In the air, press and hold Jump to
#            fire the rockets and climb (up to FLY_CEILING over the ground), steer with the stick, let go to float
#            back down gently. The rockets burn fuel (FLY_FUEL seconds), which fills back up on the ground and from
#            any boost. No flying in a race on the ground: the rockets just boost there.
#   Simple:  Settings.control_style "simple": one trick button (tap to flip, hold to grab, with a full meter it's the
#            special), grinds lock on by themselves when she comes down near a rail, and Grind on the flat is a manual.

signal bailed
signal landed(clean: bool)
signal popped                        # an ollie (or a hop off a rail)
signal slipped                       # Relaxed or Normal saved her from a fall (off a rail, out of a manual)

enum State { ROLL, AIR, GRIND, BAIL }

const FEET := 0.8                    # from the body's middle down to her feet (the collision capsule's half height)
const FLOOR_MIN_Y := 0.17            # ground up to 80 degrees steep counts as something to ride on
const SNAP := 0.35                   # how far she's pulled down onto a slope that drops away under her
const CREASE := 0.2                  # going uphill, a bend in the ground this sharp or less (radians) she rides over
const HILL_MIN_Y := 0.75             # ground this flat or flatter (about 40 degrees) is a hill she can push up
const STEP := 0.32                   # kerbs and steps this high she rolls up onto by herself
const SIDE_RADIUS := 0.35            # the capsule's radius
const Bumps := preload("res://scripts/bumps.gd")
const BUMP_MIN := 4.5                # m/s straight into a wall on a ride before it's a bump (scripts/bumps.gd)
const BUMP_FULL := 14.0
const BUMP_BOUNCE := 0.6             # a board bounces back off a wall a bit less than feet do
const BAIL_LINES := ["Whoops!", "Oof!", "Wobbly!", "Banana peel!", "Bonk!", "Ta-da? No...", "Wipeout!"]
const SLIP_LINES := ["Phew!", "Saved it!", "Close one!", "Wobble... OK!"]
# Rocket flight (rocket rides: "flight" in scripts/rides.gd)
const FLY_FUEL := 5.0                # seconds of rocket burn on a full tank
const FLY_REFUEL := 1.4              # tank filled per second while rolling on the ground
const FLY_CLIMB := 7.5               # how fast the rockets lift her (m/s)
const FLY_LIFT := 26.0               # ...and how quickly they get there
const FLY_CEILING := 32.0            # metres over the ground she can climb to
const FLY_TURN := 2.4                # radians a second of steering in the air
const FLY_SPEED := 1.2               # flying speed, times the ride's pushing speed
const FLY_FLOAT := 6.0               # after flying, she never comes down faster than this (soft landings)
const FLY_GLIDE := 2.5               # ...or this, while Jump is held with the tank empty
const HOLD_FOR_GRAB := 0.2           # Simple controls: holding the trick button this long is a grab, not a flip
# How forgiving the skating is, by Settings.skate_assist. land: the ride's landing window times this. finish_flip:
# landing mid-flip still counts once the flip is this far round (1.0+: never). slip: falling off a rail or out of a
# manual just ends it. keep_combo: how much of the combo a bail still pays. keep_special: the special meter stays.
# get_up: the ride's bail time times this. balance: the balance needle's wander times this.
const ASSIST := [
	{"land": 1.9, "finish_flip": 0.0, "slip": true, "keep_combo": 1.0, "keep_special": true, "get_up": 0.45, "balance": 0.55},
	{"land": 1.4, "finish_flip": 0.5, "slip": true, "keep_combo": 0.5, "keep_special": true, "get_up": 0.65, "balance": 0.8},
	{"land": 1.0, "finish_flip": 9.0, "slip": false, "keep_combo": 0.0, "keep_special": false, "get_up": 1.0, "balance": 1.0},
]

var p: Player
var ride: Dictionary = Rides.BOARD
var state := State.ROLL
var rng := RandomNumberGenerator.new()

var _yaw := 0.0                      # which way the board points (the model faces +Z, so atan2(x, z))
var fakie := false                   # riding backwards (landed the other way round): she keeps that stance
var _normal := Vector3.UP            # the ground under the board (UP in the air)
var _grounded := false               # touching something to ride on after the last move (see _move)
var _ground_n := Vector3.UP          # ...and which way it faces
var _charge := -1.0                  # ollie charge 0..1 while Jump is held; -1 when not crouching
var _coyote := 0.0                   # a moment after rolling off an edge when an ollie still works
var _air_time := 0.0
var _air_spin := 0.0                 # how far she has turned on purpose in this air (radians, signed)
var _vert := false                   # this air started straight up off a steep ramp
var _auto_turn := 0.0                # vert: the half turn still to do by herself before landing
var _grind_buffer := 0.0             # a Grind press is remembered this long
var _mount_hold := false             # Grind is still held from the press that hopped her on (same button): ignore it
var _rail: GrindRail
var _rail_offset := 0.0
var _rail_dir := 1.0                 # +1 along the rail's curve, -1 against it
var _rail_speed := 0.0
var _rail_snap := 0.0                # eases her onto the rail over a moment instead of teleporting
var _snap_from := Vector3.ZERO
var _last_rail: GrindRail            # just came off this one: don't snap straight back on
var _last_rail_timer := 0.0
var balance := 0.0                   # -1..1 on a grind; off either end and she falls off
var _balance_vel := 0.0
var _grind_time := 0.0
var _grind_metres := 0.0             # how far along this one rail she's ground (the request board asks for long ones)
var _bail_timer := 0.0
var _spark_timer := 0.0
var _lean := 0.0                     # visual lean into turns and on rails
var _crouch := 0.0                   # visual squash while charging an ollie
var _pop_t := 0.0                    # the "ollie" clip (hero_base) plays this much longer after a pop
var _stars: Node3D                   # circling her head after a bail
var _board_tween: Tween              # the board flying off on its own in a bail
var _roll_sound: AudioStreamPlayer
var _grind_sound: AudioStreamPlayer
var hud                              # scripts/skate_hud.gd
var tricks := SkateTricks.new()
var _stick := Vector2.ZERO           # the stick (or WASD) this frame, not turned by the camera
var _manual := 0                     # rolling on two wheels: 1 a manual (on the tail), -1 a nose manual, 0 not
var _since_fwd_tap := 9.0            # seconds since forward, and back, were last pushed (for starting a manual)
var _since_back_tap := 9.0
var _grind_style := "fifty"
var _flip_press := 9.0               # seconds since Flip, and Grab, were pressed (together = the special)
var _grab_press := 9.0
var _was_fwd := false
var _was_back := false
var _pushing := false                # pushing along on the flat (skaters stride for it)
var _feet := []                      # skates to keep under her feet: [skate, skeleton, bone] (scenes/player/ride_kit.gd)
var _ride_anim: AnimationPlayer      # the ride's own animation (the BMX's pedals)
var _flames: Node3D                  # a rocket ride's flames (ride_kit.gd), bigger while pushing and boosting
var _shown_yaw := 0.0                # where the model is turned right now (it catches up with _yaw)
var body_turn := 0.0                 # riding fakie she turns round on the board to look where she's going (0 or PI;
                                     # Hayden, 14 Nov playtest: "they need to be looking forward"). The board under
                                     # her is turned back by the same amount, so it still points the fakie way.
var _shown_up := Vector3.UP          # ...and which way is up for it
var _trick_hold := -1.0              # Simple controls: how long the trick button's been held this air (-1: it isn't)
# Races (scripts/races.gd): boost pads and the Zoom Star push her past her own top speed for a moment, goo slows
# her down, and the Bubble Shield turns any fall into a wobble.
var _boost_time := 0.0               # seconds of boost left
var _boost_speed := 0.0              # how much faster than her pushing speed a boost carries her
var _slow_time := 0.0                # seconds of goo left
var _boost_fade := 0.0               # after a boost, a moment of easing back down to her own speed
var flow_speed := 0.0                # in the flow (a whole set of a race's speed coins: Races, race_flow.gd), this much
                                     # quicker pushing speed and top speed (eased up and down by Races)
var shielded := false
var _base_ride: Dictionary = Rides.BOARD     # the ride's own numbers, before upgrades
var fuel := FLY_FUEL                 # rocket fuel left (seconds)
var flying := false                  # the rockets are firing right now
var _flew := false                   # flew in this air: plane steering, and a soft landing
var _fly_armed := false              # Jump was pressed fresh in this air (not the ollie's hold)
var on_water := false                # a hover ride floating on water
var _water_fx := 0.0


func setup(player: Player) -> void:
	p = player
	tricks.ride = ride
	_roll_sound = _loop_player("skate_roll")
	_grind_sound = _loop_player("skate_grind")
	hud = CanvasLayer.new()
	hud.name = "SkateHUD"
	hud.set_script(load("res://scripts/skate_hud.gd"))
	add_child(hud)
	hud.watch(tricks)
	hud.visible = false
	tricks.added.connect(_on_trick)
	tricks.banked.connect(_on_banked)
	Races.upgraded.connect(func() -> void: ride = Races.tuned(_base_ride))


func set_ride(r: Dictionary, parts: Dictionary) -> void:
	# A different rider and ride (scenes/player/player.gd, set_rider), with any upgrades from Zippy's Tune-Up
	# (scripts/races.gd)
	_base_ride = r
	ride = Races.tuned(r)
	tricks.lose()
	tricks.ride = r
	_feet = parts.get("feet", [])
	_ride_anim = parts.get("anim")
	_flames = parts.get("flames")


func start() -> void:
	# Hopping on: rolling, facing the way she was facing
	state = State.ROLL
	_yaw = p.visual.rotation.y
	fakie = false
	_shown_yaw = _yaw
	body_turn = 0.0
	_shown_up = Vector3.UP
	_charge = -1.0
	balance = 0.0
	# E / Y is both the board button and Grind (scripts/game.gd, _board_button_free), so the press that hopped her on
	# is a Grind press too: without this she locked onto the nearest rail or edge the moment she stepped on (or went
	# into a manual with Simple controls). That press, and holding it, doesn't count until it's let go.
	_grind_buffer = 0.0
	_mount_hold = Input.is_action_pressed("skate_grind")
	_grounded = p.is_on_floor()
	_ground_n = p.get_floor_normal() if _grounded else Vector3.UP
	# On the board she moves as a free body and works out the ground herself (_move): Godot's walking rules would
	# flatten her speed on every slope and stop her riding up anything steeper than a gentle hill.
	p.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	p.wall_min_slide_angle = 0.0
	hud.visible = true
	# Every edge round here can be ground (scripts/edge_rails.gd), made the first time anyone rides in this place
	EdgeRails.add_to.call_deferred(get_tree().current_scene)
	# The first time on a ride: how to ride, and Rook offers a skate lesson (scripts/tips.gd, scripts/skate_lesson.gd)
	Tips.show_tip("ride")
	fuel = FLY_FUEL
	flying = false
	_flew = false
	if bool(ride.get("flight", false)):
		Tips.show_tip("rocket_flight")
	elif hovers():
		Tips.show_tip("hover_ride")
	SkateLesson.offer.call_deferred()


func stop() -> void:
	# Stepping off: back to walking rules, upright
	if state == State.BAIL:
		_end_bail()
	tricks.bank()
	_manual = 0
	state = State.ROLL
	_rail = null
	p.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	p.wall_min_slide_angle = deg_to_rad(15.0)
	p.visual.basis = Basis(Vector3.UP, p.visual.rotation.y)
	p.visual.position = Vector3.ZERO
	p.tumble.scale = Vector3.ONE
	_roll_sound.stop()
	_grind_sound.stop()
	hud.visible = false


func can_step_off() -> bool:
	return state == State.ROLL and _charge < 0.0


func rail_in_reach() -> bool:
	return _find_rail() != null


func is_bailing() -> bool:
	return state == State.BAIL


static func assist() -> Dictionary:
	return ASSIST[clampi(Settings.skate_assist, 0, ASSIST.size() - 1)]


static func simple() -> bool:
	return Settings.control_style == "simple"


func can_shoot() -> bool:
	# The Star Popper on the ride (scripts/star_popper.gd): from the hip only, whenever she's not tumbling in a bail,
	# and only for riders with a hand free ("popper" in scripts/rides.gd)
	return bool(ride.get("popper", true)) and state != State.BAIL


func boost(extra: float, seconds: float) -> void:
	# A boost pad or the Zoom Star (scripts/races.gd): straight up to pushing speed plus this much, for a moment,
	# and the goo's let go of her
	extra *= float(ride.get("boost_power", 1.0))          # rocket rides push harder (Rides.HERO_RIDES)
	_boost_speed = maxf(extra, _boost_speed if _boost_time > 0.0 else 0.0)
	_boost_time = maxf(_boost_time, seconds)
	_slow_time = 0.0
	fuel = FLY_FUEL                                       # and fills the rockets' tank


func boosting() -> bool:
	return _boost_time > 0.0


func gooed(seconds: float) -> void:
	# Rolling through a goo puddle in a race: slow going for a moment, unless the Bubble Shield keeps it off her
	if shielded or _boost_time > 0.0 or hovers():
		return                                        # hover rides float over goo
	_slow_time = maxf(_slow_time, seconds)


func is_on_ground() -> bool:
	return state == State.ROLL and _grounded


func slowed() -> bool:
	return _slow_time > 0.0


func spring(power: float) -> void:
	# The Super Spring (scripts/races.gd): a huge hop from wherever she is on the ground, the same as an ollie
	if state != State.ROLL or not _grounded:
		return
	p.velocity += Vector3.UP * power
	_pop()


func hovers() -> bool:
	return bool(ride.get("hover", false))


func can_fly() -> bool:
	# Rocket rides, outside a race on the ground (the Sky Rings is the mothership's, so no rocket rides there either)
	return bool(ride.get("flight", false)) and not Races.racing()


func grinding() -> bool:
	return state == State.GRIND


func on_pop(enemy: Node, bubble: Node) -> void:
	# A bubble popped something (StarPopper.popped). While riding, that's a Pop! in the combo (skate_tricks.gd).
	if not Game.riding or enemy == null:
		return
	var kind := "gloop"
	var path := String(enemy.get_script().resource_path) if enemy.get_script() else ""
	if path.ends_with("crocodillo.gd"):
		kind = "croc"
	elif path.ends_with("gloop_king.gd"):
		kind = "king"
	var on_grind := state == State.GRIND or (bubble != null and bool(bubble.get_meta("from_grind", false)))
	tricks.pop(kind, (state == State.ROLL and _manual == 0) or state == State.BAIL, on_grind)
	hud.shout(String(SkateTricks.POPS[kind][0]), Color(0.55, 1.0, 0.9))


func balancing() -> bool:
	# On a rail or in a manual: the balance meter is up
	return state == State.GRIND or (state == State.ROLL and _manual != 0)


# -----------------------------------------------------------------------------
# The physics step (called by the player instead of its own while riding)
# -----------------------------------------------------------------------------
func physics(delta: float) -> void:
	var input := Vector2.ZERO if p.input_locked else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_stick = input
	var dir := _camera_dir(input)
	_pushing = false
	if _mount_hold and not Input.is_action_pressed("skate_grind"):
		_mount_hold = false
	_grind_buffer = 0.25 if Input.is_action_just_pressed("skate_grind") and not p.input_locked and not _mount_hold \
			else _grind_buffer - delta
	_flip_press = 0.0 if Input.is_action_just_pressed("skate_flip") and not p.input_locked else _flip_press + delta
	_grab_press = 0.0 if Input.is_action_just_pressed("skate_grab") and not p.input_locked else _grab_press + delta
	_last_rail_timer -= delta
	if _boost_time > 0.0 and _boost_time - delta <= 0.0:
		_boost_fade = 2.5
	_boost_time -= delta
	_boost_fade -= delta
	_slow_time -= delta
	if p._stun_timer > 0.0 and state != State.BAIL:
		bail()                                        # an enemy knocked her off the board
	match state:
		State.ROLL:
			_roll(dir, delta)
		State.AIR:
			_air(input, dir, delta)
		State.GRIND:
			_grind(input, delta)
		State.BAIL:
			_bailing(delta)
	RenderingServer.global_shader_parameter_set("nina_pos", p.global_position)   # plants lean away from her
	if p._spin_timer > 0.0 or absf(p.tumble.rotation.x) > 0.001:
		p._update_spin(delta)                         # a bail's tumble, or the special's somersault
	_pose(delta)
	_sounds()
	hud.update_skate(self)


func _grind_held() -> bool:
	# Holding Grind locks onto rails as she reaches them, but not while it's still the press that hopped her on
	return Input.is_action_pressed("skate_grind") and not _mount_hold


func _camera_dir(input: Vector2) -> Vector3:
	# Steering is relative to the camera, like walking. The camera swings round behind her as she rolls, so it soon
	# feels like steering the board itself. While she aims the camera is the player's to look round with, so then
	# forward is where she's going and left and right carve from there, and looking about never turns the board.
	var b := p.spring_arm.global_transform.basis
	var forward := Vector3(-b.z.x, 0, -b.z.z).normalized()
	var right := Vector3(b.x.x, 0, b.x.z).normalized()
	if p.popper and p.popper.aiming:
		var going := Vector3(p.velocity.x, 0, p.velocity.z)
		forward = going.normalized() if going.length() > 1.0 else _heading()
		right = forward.cross(Vector3.UP)
	return (right * input.x - forward * input.y).normalized()


func _facing() -> Vector3:
	return Vector3(sin(_yaw), 0, cos(_yaw))


func _heading() -> Vector3:
	# The way she rolls: where the board points, or straight behind it when she's riding fakie
	return -_facing() if fakie else _facing()


func _stance_yaw(dir: Vector3) -> float:
	# Where the board points while she rolls along dir: along it, or turned right round when she's fakie
	return atan2(dir.x, dir.z) + (PI if fakie else 0.0)


# --- Rolling ------------------------------------------------------------------
func _roll(dir: Vector3, delta: float) -> void:
	if not _grounded:
		_leave_ground()
		_air(Vector2.ZERO, Vector3.ZERO, delta)
		return
	var n := _ground_n
	_normal = n
	fuel = minf(fuel + FLY_REFUEL * delta, FLY_FUEL)
	var v := p.velocity
	v -= n * v.dot(n)                                  # roll along the ground, never into it
	var g := p.get_gravity()
	var pull := (g - n * g.dot(n)) * float(ride.slope)        # slopes and ramps pull her down them
	var fwd0 := v.normalized() if v.length() > 0.3 else _plane(_heading(), n)
	# Pushing up a hill (not a ramp), her legs do most of the work: only part of the hill's pull holds her back, so
	# she can push all the way up. Coasting, the hill takes it all, and she rolls back down.
	var uphill := pull.dot(fwd0) < 0.0
	if uphill and dir and n.y > HILL_MIN_Y and _manual == 0 and fwd0.dot(_plane(dir, n)) > 0.3:
		pull *= float(ride.uphill_pull)
	v += pull * delta
	var speed := v.length()
	var fwd := v / speed if speed > 0.3 else _plane(_heading(), n)
	tricks.update_ground(delta)
	_manual_input(speed, n, delta)
	if _manual != 0:
		if not _balance(-_stick.y, float(ride.manual_drift), float(ride.manual_control), delta):
			if assist().slip:
				_end_manual()                              # down on four wheels, and the combo carries on
				_slip()
			else:
				bail()
				return
		dir = _camera_dir(Vector2(_stick.x, 0.0))       # forward and back are for balancing now, not pushing
	if dir and _manual != 0:
		var side := _plane(dir, n)
		fwd = fwd.rotated(n, clampf(fwd.signed_angle_to(side, n), -float(ride.carve) * delta, float(ride.carve) * delta)).normalized()
		speed = move_toward(speed, 0.0, float(ride.coast) * delta)
	elif dir:
		var want := _plane(dir, n)
		var along := fwd.dot(want)
		if along < -0.5 and speed > 1.0:
			speed = move_toward(speed, 0.0, float(ride.brake) * delta)          # pulling back: brake
		else:
			# Carve toward where she's steering; standing still she can turn on the spot more quickly
			var rate := float(ride.carve) * (1.0 + 2.0 * (1.0 - clampf(speed / 3.0, 0.0, 1.0)))
			fwd = fwd.rotated(n, clampf(fwd.signed_angle_to(want, n), -rate * delta, rate * delta)).normalized()
			_lean = lerpf(_lean, clampf(fwd.signed_angle_to(want, n), -0.6, 0.6) * clampf(speed / 8.0, 0.0, 1.0), 0.15)
			# Pushing: on the flat and up or down hills (not up a ramp's steep face). From a standstill the first kicks are
			# the strongest, so she gets going quickly, then it tapers off toward her pushing speed.
			var push := float(ride.push_speed) + flow_speed
			_pushing = speed < push and along > 0.0 and n.y > HILL_MIN_Y
			if _pushing:
				var kick := 1.0 + float(ride.push_kick) * (1.0 - clampf(speed / push, 0.0, 1.0))
				speed = move_toward(speed, push, float(ride.push_accel) * kick * maxf(along, 0.3) * delta)
	else:
		speed = move_toward(speed, 0.0, float(ride.coast) * delta)
		_lean = lerpf(_lean, 0.0, 0.1)
	var cap := float(ride.max_speed) + flow_speed
	if _boost_time > 0.0:
		speed = maxf(speed, float(ride.push_speed) + _boost_speed)
		cap += _boost_speed
	elif _boost_fade > 0.0 and speed > float(ride.push_speed) + flow_speed and n.y > HILL_MIN_Y:
		# Holding a direction never slows her on the flat, so without this a boost would last as long as she kept
		# steering. Down a ramp or a steep hill she keeps whatever speed it gives her.
		speed = move_toward(speed, float(ride.push_speed) + flow_speed, 3.5 * delta)
	if _slow_time > 0.0:
		speed = minf(speed, float(ride.push_speed) * 0.45)
	v = fwd * minf(speed, cap)
	# Turning on the spot counts too: standing still, her heading comes from the board, so if it only followed her
	# moving, a board pointing straight at the camera never turned round when you pushed away from it
	if speed > 0.3 or (dir and _manual == 0):
		_yaw = _stance_yaw(fwd)
	if speed > 2.0:
		p.spring_arm.follow(atan2(-v.x, -v.z), delta)

	# Ollie: crouch while Jump is held, pop on letting go (out of a manual too, which keeps the combo going)
	if _ollie_input(delta):
		v += Vector3.UP * lerpf(float(ride.ollie_min), float(ride.ollie_max), _charge)
		_pop()
	elif _grind_buffer > 0.0 or _grind_held():
		if _try_grind():
			return
		# Simple controls: Grind on the flat with no rail near is a manual
		if simple() and _grind_buffer > 0.0 and _manual == 0 and speed > 1.5 and n.y > 0.9 and _charge < 0.0:
			_grind_buffer = 0.0
			_start_manual(1)
	_move(v, state == State.ROLL)
	if state == State.ROLL and not _grounded:
		_leave_ground()


func _move(v: Vector3, on_ground: bool) -> void:
	# Moves her, and works out whether she ended up on something to ride on. On the ground she's pressed lightly into
	# it, so she keeps touching it all the way up a ramp; where the ground drops away gently under her (the far side
	# of a bump, the start of a slope) she's pulled down onto it, but not where it ends (the top of a ramp).
	var before := p.global_transform
	p.velocity = v - _ground_n * 0.8 if on_ground else v
	p.move_and_slide()
	var was := _grounded
	_grounded = false
	var best := -2.0
	var blocked := false
	var flat := Vector3(v.x, 0, v.z)
	var feet_y := before.origin.y - FEET
	for i in p.get_slide_collision_count():
		var col := p.get_slide_collision(i)
		var n := col.get_normal()
		# Bumping the top corner of something low (a kerb, a step) while rolling on the flat: that's a step to
		# roll up, not a steep slope to ride
		var low_corner := was and _ground_n.y > 0.9 and n.y < HILL_MIN_Y and n.dot(flat.normalized()) < -0.2 \
			and col.get_position().y - feet_y > 0.02 and col.get_position().y - feet_y < STEP + 0.02
		if low_corner or (n.y <= FLOOR_MIN_Y and n.dot(flat.normalized()) < -0.3):
			blocked = true
		elif n.y > FLOOR_MIN_Y and n.dot(_ground_n) > best:
			best = n.dot(_ground_n)
			_ground_n = n
			_grounded = true
	# Rolling into a kerb or a step: hop up onto it rather than stopping dead (a board's wheels would ride up it)
	if blocked and on_ground and was and flat.length() > 0.8 and _step_up(before, flat, v):
		return
	# A boink off a wall or a tree (not the kerb she just rolled up, not a ramp she rides). The slide's contacts are
	# still the ones from move_and_slide() above: the step-up only tested moves.
	if Bumps.after_slide(p, v, p.model, BUMP_MIN, BUMP_FULL, FEET, 0.12, FLOOR_MIN_Y, BUMP_BOUNCE) >= 0.0:
		var back := Vector3(p.velocity.x, 0, p.velocity.z)
		if back.dot(flat) < 0.0 and back.length() > 0.3:
			fakie = not fakie                         # bounced straight back: she rolls away backwards, board the same way round
		v = p.velocity
	# Going up a slope she's moving upwards, but along the ground: where a road's surface bends a little over a crease
	# (a race circuit's road climbing round a bend is made of slightly twisted pieces) she stays on it too, instead of
	# hopping off every crease and plopping back down (Hayden, 14 Nov 2026, Observatory Hill). Over a real lip (the top
	# of a ramp or a quarter pipe, much more than a crease) she still flies off.
	var along := v.y <= 0.3 or v.dot(_ground_n) <= 0.3
	if not _grounded and was and on_ground and along:
		var hit := p.move_and_collide(-_ground_n * SNAP, true)
		if hit and hit.get_normal().y > FLOOR_MIN_Y and (v.y <= 0.3 or hit.get_normal().angle_to(_ground_n) < CREASE):
			p.global_position += hit.get_travel()
			_ground_n = hit.get_normal()
			_grounded = true
	if not _grounded:
		p.velocity = v if on_ground else p.velocity     # not the press into the ground she just left
		_ground_n = Vector3.UP
	_float_on_water()


func _float_on_water() -> void:
	# Hover rides skim over water instead of sinking into it: wherever her feet would go under a water surface
	# (scripts/water.gd), the surface is her ground
	var was := on_water
	on_water = false
	if not hovers() or state == State.GRIND:
		return
	var at := p.global_position
	for w in get_tree().get_nodes_in_group("water"):
		if not w.has_method("covers") or not w.covers(at.x, at.z):
			continue
		var top := float(w.water_y) + 0.04
		if at.y - FEET > top + 0.02 or p.velocity.y > 1.0:
			continue
		p.global_position.y = top + FEET
		if p.velocity.y < 0.0:
			p.velocity.y = 0.0
		_grounded = true
		_ground_n = Vector3.UP
		on_water = true
		break
	if on_water:
		_water_fx -= get_physics_process_delta_time()
		var flat := Vector2(p.velocity.x, p.velocity.z).length()
		if _water_fx <= 0.0 and flat > 1.0:
			_water_fx = clampf(0.5 - flat * 0.02, 0.12, 0.4)
			var s := get_tree().current_scene
			var under := Vector3(at.x, p.global_position.y - FEET, at.z)
			Fx.ripple(s, under)
			Fx.burst(s, under, Color(0.8, 1.0, 0.95, 0.8), 4, 0.06, 2.0, -8.0, 0.5, 35.0)
		if not was:
			Audio.play("splash", -10.0, 0.1)


func _step_up(from: Transform3D, flat: Vector3, v: Vector3) -> bool:
	# Lift her by up to STEP, move her on, and set her down on whatever's there; false if there's no room
	var up := Vector3.UP * STEP
	if p.test_move(from, up):
		return false
	var raised := from.translated(up)
	var ahead := flat.normalized() * maxf(flat.length() * get_physics_process_delta_time(), 0.12)
	if p.test_move(raised, ahead):
		return false                                      # too tall: a wall, not a step
	p.global_transform = raised.translated(ahead)
	var down := p.move_and_collide(Vector3.DOWN * (STEP + 0.05), true)
	if down == null or down.get_normal().y <= FLOOR_MIN_Y:
		p.global_transform = from                         # nothing to stand on up there
		return false
	p.global_position += down.get_travel()
	_ground_n = down.get_normal()
	_grounded = true
	p.velocity = v
	if flat.length() > 3.0 and bool(Settings.bumps):
		Juice.rumble(0.12, 0.05)                          # a little clack of the wheels up the kerb
		Juice.blip("tick", 0.6, -18.0)
	return true


func _manual_input(speed: float, n: Vector3, delta: float) -> void:
	# Forward then back quickly: a manual. Back then forward: a nose manual. Only rolling along on the flat.
	_since_fwd_tap += delta
	_since_back_tap += delta
	var fwd_now := _stick.y < -0.6
	var back_now := _stick.y > 0.6
	var fwd_new := fwd_now and not _was_fwd
	var back_new := back_now and not _was_back
	if _manual == 0 and speed > 1.5 and n.y > 0.9 and _charge < 0.0:
		if back_new and _since_fwd_tap < 0.35:
			_start_manual(1)
		elif fwd_new and _since_back_tap < 0.35:
			_start_manual(-1)
	if fwd_new:
		_since_fwd_tap = 0.0
	if back_new:
		_since_back_tap = 0.0
	_was_fwd = fwd_now
	_was_back = back_now


func _start_manual(kind: int) -> void:
	_manual = kind
	balance = rng.randf_range(-0.1, 0.1)
	_balance_vel = 0.0
	_grind_time = 0.0
	_since_fwd_tap = 9.0
	_since_back_tap = 9.0
	tricks.start_live(ride.tricks.manual if kind > 0 else ride.tricks.nose_manual, 50, 120.0)


func _end_manual() -> void:
	if _manual != 0:
		_manual = 0
		balance = 0.0
		tricks.end_live()


func _balance(push: float, drift: float, control: float, delta: float) -> bool:
	# The balance needle: it wanders, and wants to keep falling the way it leans, more and more the longer she
	# holds it. push (-1..1) shoves it back. False once it's gone off the end.
	_grind_time += delta
	var wobble := drift * float(assist().balance) * (0.7 + _grind_time * 0.18)
	_balance_vel += (rng.randf_range(-1.0, 1.0) * 3.0 + balance * 2.2) * wobble * delta
	_balance_vel += push * control * delta
	_balance_vel *= exp(-1.5 * delta)
	balance += _balance_vel * delta
	tricks.update_live(delta)
	return absf(balance) < 1.0


func _ollie_input(delta: float) -> bool:
	# True on the frame she pops. Holding charges it.
	if p.input_locked:
		_charge = -1.0
		return false
	if Input.is_action_pressed("jump"):
		_charge = clampf(maxf(_charge, 0.0) + delta / float(ride.charge_time), 0.0, 1.0)
		return false
	return _charge >= 0.0


func _pop() -> void:
	var off_ground := state == State.ROLL               # an ollie, not hopping off a rail
	_end_manual()
	tricks.keep_going()
	state = State.AIR
	_air_time = 0.0
	_air_spin = 0.0
	_vert = false
	_auto_turn = 0.0
	_coyote = 0.0
	_charge = -1.0
	_trick_hold = -1.0
	_normal = Vector3.UP
	_fly_armed = false
	_flew = false
	flying = false
	Audio.play("skate_pop", -2.0, 0.08)
	_pop_t = 0.4
	Juice.squash(p.model, -0.15, 0.2)
	if off_ground:
		Juice.dust(p.get_parent(), p.global_position - Vector3.UP * FEET, 0.25)   # the tail snapping the ground
	popped.emit()


func _leave_ground() -> void:
	# Rolled off an edge, or up and off a ramp. Off a steep ramp going up, it's a vert air: no flying off over the
	# top, she goes straight up and comes back down onto the same ramp, turning round on the way.
	_end_manual()
	tricks.keep_going()
	state = State.AIR
	_air_time = 0.0
	_air_spin = 0.0
	_auto_turn = 0.0
	_vert = false
	_coyote = 0.15
	_trick_hold = -1.0
	_fly_armed = false
	_flew = false
	flying = false
	var v := p.velocity
	var out := Vector3(_normal.x, 0, _normal.z)
	if _normal.y < 0.6 and v.y > 1.0 and out.length() > 0.1:
		out = out.normalized()
		v -= out * v.dot(out)                          # nothing carrying her over the lip
		v += out * 0.6                                 # a touch back toward the ramp, so she lands on it
		p.velocity = v
		_vert = true
		_auto_turn = PI
	_normal = Vector3.UP


# --- In the air ---------------------------------------------------------------
func _air(input: Vector2, dir: Vector3, delta: float) -> void:
	_air_time += delta
	var v := p.velocity
	var g := p.get_gravity()
	v += g * delta * (1.0 if v.y > 0.0 else float(ride.fall_gravity))
	# Riders with wings (Pip) float down slowly while Jump is held
	if float(ride.glide) > 0.0 and v.y < -float(ride.glide) and Input.is_action_pressed("jump") and not p.input_locked:
		v.y = move_toward(v.y, -float(ride.glide), 25.0 * delta)
	# Rocket rides: hold Jump to fly
	v = _fly(v, dir, delta)
	if _flew:
		input = Vector2.ZERO                          # left and right steer the flight, not spin her
	elif dir and not _vert:
		var h := Vector3(v.x, 0, v.z)
		var hs := h.length()
		h = (h + dir * float(ride.air_drift) * delta).limit_length(maxf(hs, 2.0))
		v.x = h.x
		v.z = h.z
	# Spinning: left and right turn her (the board turns with her)
	if input.x != 0.0 and not p.input_locked:
		var turn := -input.x * float(ride.spin_speed) * delta
		_yaw += turn
		_air_spin += turn
	_air_tricks(delta)
	tricks.update_air(delta)
	# Vert: turn round by herself, spread over the time she'll be up there
	if _auto_turn > 0.0:
		var hang := maxf(2.0 * maxf(v.y, 0.5) / g.length(), 0.25)
		var step := minf(_auto_turn, PI / hang * delta * 1.3)
		_yaw += step
		_auto_turn -= step
	# Rolled off an edge a moment ago: an ollie still works
	_coyote -= delta
	if _coyote > 0.0 and _ollie_input(delta):
		v.y = maxf(v.y, 0.0) + lerpf(float(ride.ollie_min), float(ride.ollie_max), _charge)
		_pop()
	elif _coyote <= 0.0:
		_charge = -1.0
	# Simple controls: coming down near a rail, she locks on by herself
	var auto_grind := simple() and v.y < 0.5 and _air_time > 0.15
	if (_grind_buffer > 0.0 or _grind_held() or auto_grind) and _try_grind():
		return
	_move(v, false)
	if _grounded and _air_time > 0.05:
		_land()


func _fly(v: Vector3, dir: Vector3, delta: float) -> Vector3:
	# Rocket flight. Jump pressed fresh in the air (letting go of it is what pops an ollie, so this is a second press)
	# and held fires the rockets: up she goes, steering like a little plane. Let go, or run out of fuel, and she
	# floats down, never faster than FLY_FLOAT, so even a landing from high up is soft.
	if not can_fly() or _vert:
		flying = false
		return v
	var held := Input.is_action_pressed("jump") and not p.input_locked
	if Input.is_action_just_pressed("jump") and not p.input_locked and _air_time > 0.04:
		_fly_armed = true
	var burn := _fly_armed and held and fuel > 0.0
	if burn and not flying:
		Audio.play("double_jump", -3.0, 0.05)
		Juice.rumble(0.25, 0.15)
		Fx.burst(get_tree().current_scene, p.global_position - Vector3.UP * FEET, Color(1.0, 0.7, 0.3), 10, 0.08, 3.0, -2.0, 0.5)
		if not _flew:
			hud.shout("Liftoff!", Color(1.0, 0.8, 0.45))
	flying = burn
	if flying:
		_flew = true
		fuel = maxf(fuel - delta, 0.0)
		var climb := FLY_CLIMB if _height() < FLY_CEILING else 0.0
		v.y = move_toward(v.y, climb, FLY_LIFT * delta)
		if fuel <= 0.0:
			hud.shout("Out of fuel!", Color(1.0, 0.6, 0.5))
			Audio.play("steam", -6.0, 0.05)
	elif _flew:
		var cap := FLY_GLIDE if held else FLY_FLOAT
		if v.y < -cap:
			v.y = move_toward(v.y, -cap, 30.0 * delta)
	if not _flew:
		return v
	# Steering: the stick turns where she flies; under the rockets she keeps up flying speed
	var h := Vector3(v.x, 0.0, v.z)
	var speed := h.length()
	var heading := h / speed if speed > 0.5 else _heading()
	if dir:
		var want := Vector3(dir.x, 0.0, dir.z).normalized()
		var ang := heading.signed_angle_to(want, Vector3.UP)
		heading = heading.rotated(Vector3.UP, clampf(ang, -FLY_TURN * delta, FLY_TURN * delta)).normalized()
	var fly_speed := float(ride.push_speed) * FLY_SPEED
	if flying and speed < fly_speed:
		speed = move_toward(speed, fly_speed, (8.0 if dir else 3.0) * delta)
	h = heading * speed
	v.x = h.x
	v.z = h.z
	_yaw = lerp_angle(_yaw, _stance_yaw(heading), 1.0 - exp(-8.0 * delta))
	if speed > 2.0:
		p.spring_arm.follow(atan2(-v.x, -v.z), delta)
	return v


func _height() -> float:
	# How far down the ground is under her (FLY_CEILING * 2 if it's further than that)
	var from := p.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * FLY_CEILING * 2.0)
	q.exclude = [p.get_rid()]
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	return from.y - (hit.position as Vector3).y if not hit.is_empty() else FLY_CEILING * 2.0


func _air_tricks(delta: float) -> void:
	if p.input_locked:
		return
	var dir := SkateTricks.direction_name(_stick)
	if simple():
		_simple_tricks(dir, delta)
		return
	# Flip and Grab pressed together (near enough) with a full meter: the special
	var both := _flip_press < 0.15 and _grab_press < 0.15
	if both and tricks.special >= 1.0 and (not tricks.flipping() or float(tricks.flip.time) < 0.16):
		tricks.flip = {}
		tricks.grab = {}
		if tricks.start_special():
			_flip_press = 9.0
			_grab_press = 9.0
			p._spin(float(ride.tricks.special[3]), 0.3, false)
			Fx.burst(get_tree().current_scene, p.global_position, Color(1.0, 0.6, 0.95), 18, 0.07, 4.0, 0.0, 0.8)
			hud.shout(String(ride.tricks.special[0]) + "!", Color(1.0, 0.75, 0.98))
			Audio.play(String(ride.special_sound), -4.0, 0.0)
			return
	if _flip_press == 0.0:
		tricks.start_flip(dir)
	if Input.is_action_pressed("skate_grab"):
		if not tricks.flipping():
			tricks.start_grab(dir)
	else:
		tricks.release_grab()


func _simple_tricks(dir: String, delta: float) -> void:
	# One trick button: a tap flips, holding grabs (let go to let go), and with a full meter it's the special
	if Input.is_action_just_pressed("skate_flip"):
		_trick_hold = 0.0
		if tricks.special >= 1.0 and not tricks.flipping() and tricks.start_special():
			_trick_hold = -1.0
			p._spin(float(ride.tricks.special[3]), 0.3, false)
			Fx.burst(get_tree().current_scene, p.global_position, Color(1.0, 0.6, 0.95), 18, 0.07, 4.0, 0.0, 0.8)
			hud.shout(String(ride.tricks.special[0]) + "!", Color(1.0, 0.75, 0.98))
			Audio.play(String(ride.special_sound), -4.0, 0.0)
			return
	if _trick_hold < 0.0:
		return
	if Input.is_action_pressed("skate_flip"):
		_trick_hold += delta
		if _trick_hold >= HOLD_FOR_GRAB and not tricks.flipping():
			tricks.start_grab(dir)
	else:
		if _trick_hold < HOLD_FOR_GRAB:
			tricks.start_flip(dir)
		else:
			tricks.release_grab()
		_trick_hold = -1.0


func _slip() -> void:
	# Relaxed and Normal: a wobble that would have been a fall. No tumble, and the combo goes on.
	hud.shout(SLIP_LINES[rng.randi() % SLIP_LINES.size()], Color(0.7, 0.95, 1.0))
	Audio.play("skate_land", -6.0, 0.15)
	slipped.emit()


func _land() -> void:
	var n := _ground_n
	_normal = n
	var v := p.velocity
	v -= n * v.dot(n)
	p.velocity = v
	var h := Vector3(v.x, 0, v.z)
	if _flew and h.length() > 1.0:
		_yaw = _stance_yaw(h)                          # after a flight she touches down facing where she's going
	_flew = false
	flying = false
	_fly_armed = false
	var facing := _facing()
	var clean := not tricks.flipping()               # still flipping the board: she lands on it wrong
	if not clean and float(tricks.flip.time) >= float(tricks.flip.duration) * float(assist().finish_flip):
		tricks.finish_flip()                         # near enough round (Relaxed, Normal): it counts
		clean = true
	if h.length() > 1.0:
		var off := absf(facing.signed_angle_to(h.normalized(), Vector3.UP))
		# Relaxed and Normal land wider; never so wide it runs into landing backwards
		var window := minf(float(ride.land_window) * float(assist().land), PI / 2.0 - 0.05)
		if off > PI - window:
			# Landed backwards: she keeps rolling the way she was going and the camera stays put. Only she turns round
			# on the board to face forward (Hayden, 14 Nov: "I just wanted the character's model to face forward, not
			# the camera"); the board stays the way it landed, back end first, until a spin lands it round again.
			fakie = true
		elif off < window:
			fakie = false                              # landed the right way round (a 180 out of fakie gets her back)
		else:
			clean = false
	state = State.ROLL
	_vert = false
	_auto_turn = 0.0
	if clean:
		Audio.play("skate_land", linear_to_db(clampf(absf(v.y) / 8.0 + 0.4, 0.4, 1.0)), 0.08)
		var hard := clampf(absf(v.y) / 14.0, 0.0, 1.0)
		Juice.squash(p.model, 0.1 + 0.15 * hard, 0.2)
		Juice.rumble(0.15 + 0.3 * hard, 0.1)
		Juice.dust(p.get_parent(), p.global_position - Vector3.UP * FEET, 0.2 + 0.8 * hard)
		if hard > 0.2:
			Juice.kick(Vector2.DOWN, 0.3 + 0.7 * hard)   # the camera sinks with her a little, then comes back up
		if hard > 0.5:
			Juice.shake(0.2 * hard)
			Juice.blip("thud", 1.1 - 0.3 * hard, -10.0)
		if hard > 0.85:
			Juice.hitstop(0.03)                       # only a really big drop gets the tiny freeze
		tricks.land(roundi(absf(_air_spin) / PI))
		landed.emit(true)
	else:
		landed.emit(false)
		bail()


# --- Grinding -----------------------------------------------------------------
func _find_rail() -> GrindRail:
	var feet := p.global_position - Vector3.UP * FEET
	var best: GrindRail = null
	var best_d := INF
	var low := -1.0 if state == State.AIR else -0.25       # rail below her feet: falling onto it, or just a kerb
	var high := 0.6 if state == State.AIR else 1.3         # rail above her feet: hopping up onto it from the ground
	for node in GrindRail.near(feet):                        # only the rails close by (scripts/grind_rail.gd)
		var r := node as GrindRail
		if r == null or (r == _last_rail and _last_rail_timer > 0.0):
			continue
		var o := r.closest_offset(feet)
		var d := r.point_at(o) - feet
		var side := Vector2(d.x, d.z).length()
		if side > float(ride.grind_reach) or d.y < low or d.y > high:
			continue
		if side < best_d and _rail_in_sight(r, feet):
			best_d = side
			best = r
	return best


func _try_grind() -> bool:
	var r := _find_rail()
	if r == null:
		return false
	var feet := p.global_position - Vector3.UP * FEET
	_rail = r
	_rail_offset = r.closest_offset(feet)
	var t := r.tangent_at(_rail_offset)
	var v := p.velocity
	var along := v.dot(t)
	if absf(along) < 0.5:
		along = _heading().dot(t)                        # coming at it square on: go the way she's heading
	_rail_dir = 1.0 if along >= 0.0 else -1.0
	fakie = _facing().dot(t * _rail_dir) < 0.0         # board pointing back along the rail: she grinds it fakie
	_rail_speed = maxf(Vector3(v.x, 0, v.z).length() * 0.85, float(ride.grind_min_speed))
	_rail_snap = 0.0
	_snap_from = p.global_position
	balance = rng.randf_range(-0.15, 0.15)
	_balance_vel = 0.0
	_grind_time = 0.0
	_grind_metres = 0.0
	_grind_buffer = 0.0
	_charge = -1.0
	_end_manual()
	var g: Array = ride.tricks.grinds.get(SkateTricks.direction_name(_stick), ride.tricks.grinds[""])
	_grind_style = g[1]
	tricks.start_live(g[0], 50, 150.0)
	state = State.GRIND
	Audio.play("skate_land", -4.0, 0.1)
	Juice.blip("buzz", 1.0, -14.0)
	Juice.burst(p.get_parent(), p.global_position, Color(1.0, 0.85, 0.4), 10, 0.04, 3.5, 0.35)   # sparks
	Juice.rumble(0.2, 0.1)
	return true


func _grind(input: Vector2, delta: float) -> void:
	var t := _rail.tangent_at(_rail_offset) * _rail_dir
	_rail_speed += p.get_gravity().dot(t) * 0.8 * delta     # down rails speed her up, up rails slow her
	_rail_speed = maxf(_rail_speed - float(ride.grind_friction) * delta, 2.0)
	_rail_offset += _rail_speed * _rail_dir * delta
	_grind_metres += _rail_speed * delta
	_yaw = _stance_yaw(t) + (PI / 2 if _grind_style == "slide" else 0.0)    # slides: the board across the rail
	p.velocity = t * _rail_speed
	var off_end := _rail_offset < 0.0 or _rail_offset > _rail.length()
	var target := _rail.point_at(_rail_offset) + Vector3.UP * (FEET + 0.04)
	_rail_snap = minf(_rail_snap + delta / 0.08, 1.0)
	var to := _snap_from.lerp(target, _rail_snap) if _rail_snap < 1.0 else target
	if _wall_in_way(to - p.global_position):
		# A rail that runs into a wall (or right up against one) used to carry her straight into it, and the push out
		# of it could fling her through to the other side (Hayden's 14 Nov evening playtest). Now she stops at the
		# wall and drops off the rail back the way she came.
		_leave_rail(-t * 1.5 + Vector3.UP * 1.5)
		_pop()
		return
	p.global_position = to
	p.spring_arm.follow(atan2(-t.x, -t.z), delta)

	# Balance: left and right keep the needle in the middle
	var ok := _balance(input.x, float(ride.balance_drift), float(ride.balance_control), delta)
	_lean = balance * 0.5
	if not ok:
		var side := p.visual.global_transform.basis.x * signf(balance)
		if assist().slip:
			# Relaxed and Normal: she hops off the side and rides away, the grind and the combo still counting
			_leave_rail(t * _rail_speed * 0.6 + Vector3.UP * 2.5 + side * 1.2)
			_pop()
			_slip()
			return
		tricks.lose()
		_leave_rail(t * _rail_speed * 0.5 + Vector3.UP * 1.5 + side * 2.0)
		bail()
		return
	# Jump pops her off (a tap is enough here), and the end of the rail sends her flying off it
	if Input.is_action_just_pressed("jump") and not p.input_locked:
		_leave_rail(t * _rail_speed + Vector3.UP * float(ride.ollie_min))
		_pop()
	elif off_end:
		_leave_rail(t * _rail_speed + Vector3.UP * 1.2)
		_pop()
	else:
		_spark_timer -= delta
		if _spark_timer <= 0.0 and _rail.kind == "rail":
			_spark_timer = 0.05
			Fx.burst(get_tree().current_scene, p.global_position - Vector3.UP * FEET, Color(1.0, 0.85, 0.4), 3, 0.03,
				3.0, -9.0, 0.35, 60.0)


func _wall_in_way(motion: Vector3) -> bool:
	# Would moving her body this far hit a wall: something solid facing back against the way she's going? The rail
	# itself and the ground under it don't count (they face up).
	if motion.length() < 0.001:
		return false
	var hit := KinematicCollision3D.new()
	if not p.test_move(p.global_transform, motion, hit, 0.02):
		return false
	var dir := motion.normalized()
	for i in hit.get_collision_count():
		var n := hit.get_normal(i)
		if absf(n.y) < 0.55 and n.dot(dir) < -0.3:
			return true
	return false


func _rail_in_sight(r: GrindRail, feet: Vector3) -> bool:
	# No grabbing a rail on the far side of a wall: the snap onto it would carry her straight through
	var at := r.point_at(r.closest_offset(feet))
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.6, at + Vector3.UP * 0.6)
	q.exclude = [p.get_rid()]
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or absf((hit.normal as Vector3).y) >= 0.55


func _leave_rail(v: Vector3) -> void:
	if _rail and _rail.kind == "rail" and state == State.GRIND:
		# A last flick of sparks off the end of the rail
		Juice.burst(p.get_parent(), p.global_position - Vector3.UP * FEET, Color(1.0, 0.85, 0.4), 7, 0.035, 4.0, 0.3)
	tricks.end_live()
	Requests.note("grind", _grind_metres)
	_last_rail = _rail
	_last_rail_timer = 0.35
	_rail = null
	p.velocity = v
	balance = 0.0


# --- Bailing ------------------------------------------------------------------
func bail() -> void:
	# A comedy wipeout: she tumbles, the board shoots off on its own, stars go round her head. No damage. On Relaxed
	# and Normal the combo so far is still (partly) paid, and she's up again sooner.
	if shielded:
		_slip()                                       # the Bubble Shield catches her
		return
	var a := assist()
	tricks.wipeout(float(a.keep_combo), bool(a.keep_special))   # first, so the grind she falls off doesn't count
	_manual = 0
	if state == State.GRIND:
		_leave_rail(p.velocity)
	state = State.BAIL
	_bail_timer = float(ride.bail_time) * float(a.get_up)
	_charge = -1.0
	_auto_turn = 0.0
	p._spin(0.55, 0.4, _grounded)
	Audio.play("skate_bail", -1.0, 0.1)
	Juice.shake(0.3)
	Juice.rumble(0.35, 0.2, 0.2)
	# A comic splat: a beat of freeze, a thud, the camera bumped down and a cloud of dust where she hits
	Juice.hitstop(0.05)
	Juice.blip("thud", 0.8, -8.0)
	Juice.kick(Vector2.DOWN, 0.6)
	Juice.dust(p.get_parent(), p.global_position - Vector3.UP * FEET, 0.8)
	hud.shout(BAIL_LINES[rng.randi() % BAIL_LINES.size()], Color(1.0, 0.55, 0.6))
	var board := p.board
	var from := board.global_transform
	board.top_level = true
	board.global_transform = from
	var fly := _heading() * 2.5 + Vector3.UP * 0.6
	_board_tween = board.create_tween()
	_board_tween.set_parallel()
	_board_tween.tween_property(board, "global_position", from.origin + fly, 0.5).set_trans(Tween.TRANS_QUAD)
	_board_tween.tween_property(board, "rotation:z", board.rotation.z + TAU * 1.5, 0.5)
	_add_stars()
	bailed.emit()


func _bailing(delta: float) -> void:
	_bail_timer -= delta
	var v := p.velocity
	if _grounded:
		v -= _ground_n * v.dot(_ground_n)
		v = v.move_toward(Vector3.ZERO, 9.0 * delta)        # skidding to a stop on her bottom
		v += (p.get_gravity() - _ground_n * p.get_gravity().dot(_ground_n)) * delta
		_normal = _ground_n
	else:
		v += p.get_gravity() * delta
		if _flew:
			v.y = maxf(v.y, -FLY_FLOAT * 1.5)          # knocked out of a flight: still a soft bump down
	_move(v, _grounded)
	if _stars:
		_stars.rotate_y(delta * 6.0)
	if _grounded:
		_flew = false
		flying = false
	if _bail_timer <= 0.0 and _grounded:
		_end_bail()
		state = State.ROLL
		p.velocity = Vector3.ZERO


func _end_bail() -> void:
	# The board scoots back under her feet
	fakie = false                                     # and she's back on it the usual way round
	var board := p.board
	if _board_tween:
		_board_tween.kill()
		_board_tween = null
	board.top_level = false
	board.transform = Transform3D(Basis.IDENTITY, Vector3(0, -FEET, 0))
	if _stars:
		_stars.queue_free()
		_stars = null
	p.tumble.rotation.x = 0.0
	p.tumble.scale = Vector3.ONE
	p.tumble.position.y = 0.0
	p._spin_timer = 0.0


func _on_trick(_name: String) -> void:
	# Every trick in a combo gets a tick that climbs as the combo grows, and the combo line on the HUD bumps
	Juice.blip("tick", 1.0 + 0.08 * mini(tricks.combo.size() - 1, 10), -16.0)
	hud.bump()


func _on_banked(points: int, _names: String) -> void:
	# A combo paid out: the bigger it is, the bigger the shower of gold round her
	if points < 1000 or p == null or not p.is_inside_tree():
		return
	var big := clampf(points / 10000.0, 0.0, 1.0)
	Juice.burst(p.get_parent(), p.global_position + Vector3.UP * 0.6, Color(1.0, 0.88, 0.4), 8 + int(16 * big), 0.05,
		2.0 + 2.0 * big, 0.9)


func _add_stars() -> void:
	if _stars:
		_stars.queue_free()
	_stars = Node3D.new()
	_stars.name = "BailStars"
	_stars.position = Vector3(0, 1.0, 0)
	p.add_child(_stars)
	for k in 3:
		var s := Label3D.new()
		s.text = "★"
		s.font_size = 64
		s.pixel_size = 0.006
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.modulate = Color(1.0, 0.9, 0.35)
		s.outline_size = 8
		s.position = Vector3(cos(k * TAU / 3) * 0.4, 0, sin(k * TAU / 3) * 0.4)
		_stars.add_child(s)


# -----------------------------------------------------------------------------
# How she looks: the whole body leans with the ground (up a quarter pipe she's nearly sideways), into turns and
# along the balance on a rail, and squashes down while charging an ollie.
# -----------------------------------------------------------------------------
func _pose(delta: float) -> void:
	var k := 1.0 - exp(-14.0 * delta)
	var up := _normal if state == State.ROLL or state == State.BAIL else Vector3.UP
	var new_up := _shown_up.slerp(up, k).normalized() if _shown_up.dot(up) < 0.9999 else up
	_shown_up = new_up
	var tilt := Basis(Quaternion(Vector3.UP, new_up)) if new_up.dot(Vector3.UP) < 0.9999 else Basis.IDENTITY
	if state != State.BAIL:
		_shown_yaw = lerp_angle(_shown_yaw, _yaw, 1.0 - exp(-(30.0 if state == State.AIR else 16.0) * delta))
	body_turn = move_toward(body_turn, PI if fakie and state != State.BAIL else 0.0, delta * 9.0)
	p.visual.basis = tilt * Basis(Vector3.UP, _shown_yaw + body_turn) * Basis(Vector3.BACK, -_lean * 0.6) * _body_trick()
	# Her feet stay where the capsule touches a steep ramp (its side, not the bottom of its middle)
	p.visual.position = p.visual.position.lerp((new_up - Vector3.UP) * (FEET - SIDE_RADIUS), k)
	var grabbing := 0.3 if not tricks.grab.is_empty() else 0.0
	# A little crouch while she charges a big bubble too (scripts/star_popper.gd), braced for the kick
	var bracing: float = 0.12 * float(p.popper.charge) if p.popper else 0.0
	_crouch = lerpf(_crouch, maxf(maxf(0.25 * maxf(_charge, 0.0), grabbing), bracing) + (0.1 if state == State.GRIND else 0.0), k)
	if state != State.BAIL and p._spin_timer <= 0.0:
		p.tumble.scale = Vector3(1.0 + _crouch * 0.3, 1.0 - _crouch, 1.0 + _crouch * 0.3)
		p.tumble.position.y = -FEET * _crouch
	if state != State.BAIL:
		_board_pose()
	# Grabs that are the rider's own (Superman: stretched out flat behind the bars)
	var reach := -0.7 if String(tricks.grab.get("style", "")) == "superman" else 0.0
	p.model.rotation.x = lerpf(p.model.rotation.x, reach, k)
	_feet_on_skates()
	if p.anim:
		# The rider's own trick clips where their body has them (hero_base: ollie, grind, grab, bail), else as before
		var target := String(ride.anim)
		_pop_t = maxf(_pop_t - delta, 0.0)
		if state == State.BAIL:
			target = p.clip(["bail", "fall"])
		elif state == State.GRIND:
			target = p.clip(["grind", target])
		elif state == State.AIR and not tricks.grab.is_empty():
			target = p.clip(["grab", target])
		elif state == State.AIR and _pop_t > 0.0:
			target = p.clip(["ollie", target])
		elif _pushing and String(ride.push_anim) != "":
			target = String(ride.push_anim)
		if not p.anim.has_animation(target):
			target = "idle"
		if p.anim.assigned_animation != target:
			p.anim.play(target, 0.15)
		p.anim.speed_scale = clampf(p.velocity.length() / 5.0, 0.7, 1.5) if target == String(ride.push_anim) else 1.0
	if _ride_anim:
		_ride_anim.speed_scale = clampf(p.velocity.length() / 6.0, 0.0, 2.0) if _pushing else 0.0
	if _flames and is_instance_valid(_flames):
		# Riding fakie the board's tail leads, so its rockets turn round with her to the end that's trailing: the fire
		# always comes out the back (Hayden, 14 Nov: "the fire comes out of the front instead of the back")
		(_flames.get_parent() as Node3D).rotation.y = body_turn
		var burn := 2.6 if flying else (1.8 if _boost_time > 0.0 else (1.0 if _pushing else 0.35))
		var flick := 1.0 + sin(Time.get_ticks_msec() * 0.05) * 0.12
		for f in _flames.get_children():
			if f is Node3D and not f is Light3D:
				(f as Node3D).scale = (f as Node3D).scale.lerp(Vector3(1.0, 1.0, burn * flick), minf(1.0, k * 2.0))


func _body_trick() -> Basis:
	# Flips where the rider turns over with the ride (a BMX backflip, a skater's misty flip), round her middle
	if not tricks.flipping():
		return Basis.IDENTITY
	var f := clampf(float(tricks.flip.time) / float(tricks.flip.duration), 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	match String(tricks.flip.style):
		"backflip":
			return Basis(Vector3.RIGHT, -TAU * f)
		"frontflip":
			return Basis(Vector3.RIGHT, TAU * f)
		"cork":
			return Basis(Vector3(1, 1, 0).normalized(), TAU * f)
		"roll":
			return Basis(Vector3.BACK, TAU * f)
	return Basis.IDENTITY


func _feet_on_skates() -> void:
	# Skates follow her feet as they stride, but stay level and pointing the way she rides
	for f in _feet:
		var skel := f[1] as Skeleton3D
		var bone: int = f[2]
		if skel == null or bone < 0:
			continue
		var at := skel.global_transform * skel.get_bone_global_pose(bone).origin
		var b := p.visual.global_basis.orthonormalized()
		(f[0] as Node3D).global_transform = Transform3D(b, at + b * Vector3(0, -0.09, 0.03))


func _board_pose() -> void:
	# The board flips, spins and tilts for tricks, and lifts toward her hand for a grab
	var b := Basis.IDENTITY
	var lift := 0.0
	if tricks.flipping():
		var f := clampf(float(tricks.flip.time) / float(tricks.flip.duration), 0.0, 1.0)
		f = f * f * (3.0 - 2.0 * f)
		match String(tricks.flip.style):
			"kick":
				b = Basis(Vector3.BACK, TAU * f)
			"heel":
				b = Basis(Vector3.BACK, -TAU * f)
			"impossible":
				b = Basis(Vector3.RIGHT, TAU * f)
			"shove":
				b = Basis(Vector3.UP, PI * f)
			"twirl":
				b = Basis(Vector3.UP, TAU * 2.0 * f) * Basis(Vector3.BACK, TAU * f)
			"whip":                                   # a tailwhip: the frame swings right round the bars
				b = Basis(Vector3.UP, TAU * f)
			"bar":                                    # a barspin, near enough: the front whips round and back
				b = Basis(Vector3.UP, sin(TAU * f) * 0.7)
			"cancan":
				b = Basis(Vector3.BACK, sin(PI * f) * 0.6)
		var board_style := String(tricks.flip.style) in ["kick", "heel", "impossible", "shove", "twirl"]
		lift = sin(PI * f) * (0.35 if board_style else 0.12)
	elif not tricks.grab.is_empty():
		match String(tricks.grab.style):
			"indy":
				b = Basis(Vector3.BACK, 0.4)
			"melon":
				b = Basis(Vector3.BACK, -0.4)
			"nose":
				b = Basis(Vector3.RIGHT, -0.45)
			"tail":
				b = Basis(Vector3.RIGHT, 0.45)
			"turndown":
				b = Basis(Vector3.BACK, 0.9)
			"nohander", "superman":
				b = Basis(Vector3.RIGHT, -0.15)
		lift = 0.28 if String(ride.kit) in ["board", "leaf"] else 0.08
	elif state == State.GRIND:
		match _grind_style:
			"nose":
				b = Basis(Vector3.RIGHT, 0.22)
			"tail":
				b = Basis(Vector3.RIGHT, -0.22)
	elif _manual != 0:
		b = Basis(Vector3.RIGHT, -0.3 * _manual)
		lift = 0.08
	p.board.transform = Transform3D(Basis(Vector3.UP, -body_turn) * b, Vector3(0, -FEET + lift, 0))


func _plane(d: Vector3, n: Vector3) -> Vector3:
	var out := d - n * d.dot(n)
	return out.normalized() if out.length() > 0.001 else _heading()


# -----------------------------------------------------------------------------
# Sounds: wheels rumbling with speed, the rail grinding
# -----------------------------------------------------------------------------
func _loop_player(name: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.bus = "SFX"
	var path := "res://audio/sfx/%s.wav" % name
	if ResourceLoader.exists(path):
		var s := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = s.data.size() / 2           # 16-bit mono
		a.stream = s
	add_child(a)
	return a


func _sounds() -> void:
	var speed := p.velocity.length()
	var rolling := state == State.ROLL and speed > 0.8
	if rolling and not _roll_sound.playing and _roll_sound.stream:
		_roll_sound.play()
	elif not rolling and _roll_sound.playing:
		_roll_sound.stop()
	_roll_sound.volume_db = linear_to_db(clampf(speed / 14.0, 0.05, 0.6))
	_roll_sound.pitch_scale = clampf(0.7 + speed / 20.0, 0.7, 1.5)
	var grinding := state == State.GRIND
	if grinding and not _grind_sound.playing and _grind_sound.stream:
		_grind_sound.play()
	elif not grinding and _grind_sound.playing:
		_grind_sound.stop()
	_grind_sound.pitch_scale = clampf(0.8 + _rail_speed / 25.0, 0.8, 1.4)
	_grind_sound.volume_db = -4.0
