extends RefCounted
## Original 478BC0 candidate position, before terrain and occupancy checks.
const STEPS := [12,12,12,12,8,8,8,8,3,3,3,3,2,2,-1,-1]

static func next_position(victim: Vector2i, attacker: Vector2i, timer: int) -> Vector2i:
	if timer < 0 or timer >= STEPS.size():return victim
	var delta := victim-attacker
	var direction := Vector2(delta.x >> 16, delta.y >> 16).normalized()
	var step: int = STEPS[timer]
	return victim+Vector2i(int((step << 16)*direction.x),int(((step/2) << 16)*direction.y))


static func advance(s, unit: Dictionary, source: Vector2i, timer: int) -> void:
	var id: int=unit.instance_id
	var candidate:=next_position(unit.native_pixel_fp,source,timer)
	var cell:=candidate/65536/Vector2i(32,16)
	if cell.x>=1 and cell.y>=1 and s.walkable(cell,unit.movement_type) and not s._blocked(id).has(cell):
		unit.from_cell=unit.cell
		unit.cell=cell
		unit.native_pixel_fp=candidate
