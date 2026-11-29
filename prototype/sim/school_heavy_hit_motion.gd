extends RefCounted
## Original 478BC0 candidate position, before terrain and occupancy checks.
const STEPS := [12,12,12,12,8,8,8,8,3,3,3,3,2,2,-1,-1]

static func next_position(victim: Vector2i, attacker: Vector2i, timer: int) -> Vector2i:
	if timer < 0 or timer >= STEPS.size():return victim
	var delta := victim-attacker
	var direction := Vector2(delta.x >> 16, delta.y >> 16).normalized()
	var step: int = STEPS[timer]
	return victim+Vector2i(int((step << 16)*direction.x),int(((step/2) << 16)*direction.y))
