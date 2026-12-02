extends "res://scripts/water.gd"

# Water lying in a quarter's own land (scripts/quarter_land.gd: Dawn's river, Dusk's bog). Its outline isn't a set of
# ellipses but wherever the land dips under the surface, so it asks the land. The quarter may be turned and moved
# when it's part of the Void (quarter_level.gd embedded), so points are taken into the land's own space first.

var quarter_id := ""


func _physics_process(delta: float) -> void:
	water_y = global_position.y
	super(delta)


func _in_outline(x: float, z: float) -> bool:
	var land: Script = load("res://scripts/quarter_land.gd")
	var local := global_transform.affine_inverse() * Vector3(x, global_position.y, z)
	if absf(local.x) > land.REACH - 2.0 or absf(local.z) > land.REACH - 2.0:
		return false
	return land.at(quarter_id, local.x, local.z) < land.water_level(quarter_id) - 0.05
