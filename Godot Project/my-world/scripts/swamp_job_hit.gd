extends StaticBody3D

# Something on a swamp job that bubbles, kicks and stomps can hit (scripts/swamp_jobs.gd): the fire, the bell, the
# roots of the wisp's cage. Each hit calls on_hit.

var on_hit: Callable


func shot(_power: int, _point: Vector3, _dir: Vector3) -> String:
	if on_hit.is_valid():
		on_hit.call()
	return "hit"
