extends "res://scripts/bog_wailer.gd"

# The swamp's boss (Hayden, 5 Dec 2026: "The swamps will have bosses guarding the exit that can only be unlocked
# after completing a series of events"). A great Bog Wailer, the boss version of the swamp's siren (every enemy has a
# bigger boss version), asleep under the mud on the Mire Edge, the island at the swamp's way out, behind which a Root
# Gate shuts the causeway. Three jobs round the swamp wake it (scripts/swamp_jobs.gd); then it rises, and the way out
# only opens once it's popped. Working name; it's Hayden's (and Sofi's and Grayson's) to name.
#
# It's a Bog Wailer grown SIZE times: slow, calls Mucklings more often, and has one move of its own, a Mud Slam: it
# rears up (its head swells, a "windup" sound: the tell), then slams the ground and a ring of mud rolls out (jump it,
# on the island: in the water you can't). Pop it with bubbles, stomps on its big head, or rolls, like a little one.
# Popped, it sinks for good (swamp.gd remembers it), and the Root Gate sinks with it.

signal woke

const SLAM_EVERY := 6.0
const SLAM_TELL := 1.0
const SLAM_REACH := 7.0

@export var size := 2.4
@export var title := "the Great Wailer"
var sleeping := true
var bar: Node3D
var slams := 0                           # (tests read these)
var _slam_cd := 3.0
var _slam_wind := 0.0


func _ready() -> void:
	hits = 12
	call_every = 7.0
	call_count = 4
	hear = 18.0
	walk_speed = 1.2
	wander_radius = 3.0
	respawn_time = -1.0
	xp_reward = 60
	super._ready()
	add_to_group("bosses")
	remove_from_group("bog_wailers")
	visual.scale = Vector3.ONE * size
	(_shape.shape as CapsuleShape3D).radius = 0.5 * size
	(_shape.shape as CapsuleShape3D).height = 2.0 * size
	_shape.position.y = 1.0 * size
	var hcs := _hitbox.get_child(0) as CollisionShape3D
	(hcs.shape as CapsuleShape3D).radius = 0.8 * size
	(hcs.shape as CapsuleShape3D).height = 2.9 * size
	hcs.position.y = 1.45 * size
	bar = BossBar.make(self, title.capitalize() if not title.begins_with("the ") else "The " + title.substr(4),
		eye_colour, HEAD_Y * size + 1.6, 2.4)
	_sleep()


func boss_fighting() -> bool:
	return not sleeping and not defeated


func _sleep() -> void:
	sleeping = true
	visual.visible = false
	_shape.set_deferred("disabled", true)
	_hitbox.set_deferred("monitoring", false)
	bar.visible = false


func wake(quick := false) -> void:
	# Up it comes out of the mud, shaking it off
	if not sleeping or defeated:
		return
	sleeping = false
	visual.visible = true
	_shape.set_deferred("disabled", false)
	_hitbox.set_deferred("monitoring", true)
	bar.visible = true
	_call_cd = 4.0
	if quick:
		visual.position.y = 0.0
	else:
		visual.position.y = -HEAD_Y * size - 1.0
		var tw := create_tween()
		tw.tween_property(visual, "position:y", 0.0, 2.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Fx.burst(get_parent(), global_position + Vector3(0, 0.3, 0), muck.green, 40, 0.16, 5.0, -8.0, 1.0)
		Juice.blip("wail", 0.45, -2.0)
	woke.emit()


func _physics_process(delta: float) -> void:
	if sleeping:
		return
	super._physics_process(delta)
	if defeated:
		return
	bar.set("fill", clampf(float(hp) / float(hits), 0.0, 1.0))
	_slam_step(delta)


func _slam_step(delta: float) -> void:
	if player == null or _stagger > 0.0:
		return
	if _slam_wind > 0.0:
		_slam_wind -= delta * Arsenal.slow(self)
		head.scale = Vector3.ONE * (1.0 + 0.3 * (1.0 - _slam_wind / SLAM_TELL))
		if _slam_wind <= 0.0:
			_slam()
		return
	_slam_cd -= delta
	var near := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length() < SLAM_REACH
	if _slam_cd <= 0.0 and near and winding <= 0.0 and wailing <= 0.0:
		_slam_wind = SLAM_TELL
		Juice.blip("windup", 0.5, -4.0)


func _slam() -> void:
	slams += 1
	_slam_cd = SLAM_EVERY
	var r := ShockRing.spawn(get_parent(), global_position + Vector3(0, 0.05, 0), SLAM_REACH, muck.green, 1, 1.0, "goo")
	r.name = "Mud Slam"
	Fx.burst(get_parent(), global_position + Vector3(0, 0.3, 0), muck.green, 24, 0.14, 4.5, -8.0, 0.8)
	Juice.blip("thud", 0.5, -2.0)
	Juice.shake(0.35)


func _touch_player() -> void:
	# (its head's SIZE times as high as a little one's)
	var feet := player.global_position.y - 0.8
	if player.velocity.y < 0.5 and feet > global_position.y + STOMP_ABOVE * size * 0.85:
		player.call("bounce", STOMP_BOUNCE)
		Juice.hitstop(0.05)
		take_hit(1, (player.global_position - global_position) * Vector3(1, 0, 1))
	elif player.call("is_rolling"):
		take_hit(1, player.velocity)
		player.call("bounce", 6.0)
	elif not player.call("is_invulnerable"):
		player.call("hurt", damage, global_position)


func pop(bubbled := false) -> void:
	if defeated:
		return
	super.pop(bubbled)
	_respawn_left = -1.0                         # a boss stays popped
	bar.set("fill", 0.0)
