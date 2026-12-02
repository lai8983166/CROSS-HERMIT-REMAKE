extends RefCounted
## T0001 timers are measured in the session's original elapsed units.
var wave_index := 0
var finish_due := -1
var retreating := false
var gate_breached := false
var penetrations := 0
var escaped := 0
var shown := {}
var pending := 0
var patrols := false
var student_ai := false
const OFFENSIVE := 0
const DEFENSIVE := 1
const STATIONARY := 2
const STANDBY := 3
# Skill row 29 at 6C35F0. The authored opening equips this on student 9.
const RESTORE_ROW := "1d000600050201011900780000005a000000050c0000010504030000000000000500050005000500000000000000000000000000000000000721000001000000803e000088130000"

# MAP01 table at 6A8A80 (4DA7F0), twelve bytes per waypoint: cell, wait, flags.
# Template record +A2 chooses the route. Groups 1/2 cycle outside the fort.
const ROUTES := [
	[], [Vector3i(31,94,0)],
	[Vector3i(19,73,120),Vector3i(28,71,240),Vector3i(28,85,60)],
	[Vector3i(33,71,120),Vector3i(34,85,180),Vector3i(42,74,120)],
	[Vector3i(14,89,0),Vector3i(26,79,0),Vector3i(28,75,0),Vector3i(31,65,0),Vector3i(31,45,0)],
	[Vector3i(51,85,0),Vector3i(40,82,0),Vector3i(34,77,0),Vector3i(31,65,0),Vector3i(31,45,0)],
	[Vector3i(26,79,0),Vector3i(28,75,0),Vector3i(31,65,0),Vector3i(31,45,0)],
	[Vector3i(34,85,0),Vector3i(34,77,0),Vector3i(31,65,0),Vector3i(31,45,0)],
	[Vector3i(31,65,0),Vector3i(31,45,0),Vector3i(31,30,0),Vector3i(31,20,0),Vector3i(31,12,0)],
	[Vector3i(31,30,0),Vector3i(31,20,0),Vector3i(31,12,0)],
]


func _patrol(s, enemy: Dictionary) -> void:
	var route_id: int = enemy.route_id
	var route: Array = ROUTES[route_id]
	if enemy.get("wait_until",0) > s.elapsed or route.is_empty():return
	var index: int = enemy.get("waypoint",0)
	var waypoint: Vector3i = route[index]
	var goal := Vector2i(waypoint.x,waypoint.y)
	if enemy.cell.distance_squared_to(goal) <= 2:
		var next := index+1
		if next==route.size():
			if route_id not in [2,3]:return
			next=0
		enemy.waypoint=next
		enemy.wait_until=s.elapsed+waypoint.z
		enemy.path=[]
	elif enemy.path.is_empty():
		enemy.path=s.attack_paths.route(enemy.cell,goal,1,enemy.movement_type,s.units)
		if not enemy.path.is_empty():enemy.destination=enemy.path.back()


func _search(s, actor: Dictionary, candidates: Array) -> int:
	var target := -1
	var best: int = actor.combat.attack_range+1
	for unit in candidates:
		if unit.source_state!=1 or unit.limits.hp<=0:continue
		var distance: int=s._distance(actor,unit)
		if distance<best:
			best=distance
			target=unit.instance_id
	return target


func _guard_fort(s) -> void:
	var targets: Array=s.controlled_units()
	for id in [1249,1248,1247]:targets.append(s.find_unit(id))
	var enemies_present: Array=[]
	for enemy in s.units:
		if enemy.side!=5 or enemy.category!=5 or enemy.source_state!=1 or enemy.limits.hp<=0:continue
		enemies_present.append(enemy)
		enemy.guard_target=-1 if retreating else _search(s,enemy,targets)
		if not retreating and enemy.guard_target<0:
			if not enemy.has("route_id"):
				enemy.route_id=9 if gate_breached else String(s.reserves[enemy.instance_id].record_hex).hex_decode()[0xa2]
			_patrol(s,enemy)
	for id in [1244,1245,1246]:
		var object: Dictionary=s.find_unit(id)
		if object.side!=0 or object.limits.hp<=0 or s.phases.has(id):continue
		var candidates: Array=targets.filter(func(u):return s._admitted(object,u)) if id==1246 else enemies_present
		var target := _search(s,object,candidates)
		if target>=0:s._start_attack(object,s.find_unit(target))


func set_strategy(s, id: int, mode: int) -> bool:
	if not student_ai or s._ending_phase!="active" or mode<OFFENSIVE or mode>STANDBY:return false
	var unit: Dictionary=s.find_unit(id)
	if not unit.get("controllable",false) or unit.side!=0 or unit.source_state!=1 or unit.limits.hp<=0:return false
	if unit.get("ai_strategy",STATIONARY)==mode:return false
	# Original command 13 (48EDA0) writes the individual record +9F and
	# captures the actor's current tile as the defensive base on mode 1.
	unit.ai_strategy=mode
	if mode==DEFENSIVE:unit.ai_base=unit.cell
	if mode==STANDBY:unit.standby_idle_ticks=0
	else:unit.erase("standby_idle_ticks")
	s._record_command([18,id,mode])
	return true


func _in_mask(s, a: Vector2i, b: Vector2i, radius: int) -> bool:
	var delta: Vector2i=(a-b).abs()
	return delta.x<=radius and delta.y<=radius and s.weapon_masks[radius][(delta.y+radius)*(2*radius+1)+radius+delta.x]!=0


func _seen_by_allies(s, target: Dictionary) -> bool:
	for ally in s.units:
		if ally.side==0 and ally.source_state==1 and ally.limits.hp>0 and _in_mask(s,ally.cell,target.cell,ally.combat.attack_rate):return true
	return false


func _pick_student_target(s, unit: Dictionary, mode: int) -> int:
	var best_id:=-1
	if s._normal_healer(unit):
		# 47AC80 tests the normal weapon's reach, then chooses the lowest
		# integer HP percentage up to 90. Its same-side test includes self.
		var least_health:=91
		for ally in s.units:
			if ally.side!=unit.side or ally.source_state!=1 or ally.limits.hp<=0:continue
			var percent: int=ally.limits.hp*100/ally.limits.hp_max
			if percent<least_health and _in_mask(s,unit.cell,ally.cell,unit.combat.attack_range):
				best_id=ally.instance_id
				least_health=percent
		if best_id>=0:return best_id
	var best_cost:=INF
	var sight: int=unit.combat.attack_rate
	# 47A9D0 searches the unit's own sight first, then orders by world
	# distance. 477980 phase 18 waits for weapon reach in stationary mode.
	for target in s.units:
		if target.side!=5 or target.category!=5 or target.source_state!=1 or target.limits.hp<=0:continue
		if not s._admitted(unit,target) or not _in_mask(s,unit.cell,target.cell,sight):continue
		if mode==STATIONARY and not _in_mask(s,unit.cell,target.cell,unit.combat.attack_range):continue
		var offset: Vector2=(s.position(unit)-s.position(target)).abs()
		var cost:=offset.x+offset.y
		if cost<best_cost or (cost==best_cost and target.instance_id<best_id):
			best_cost=cost
			best_id=target.instance_id
	return best_id


func _advance_student_orders(s) -> void:
	for unit in s.controlled_units():
		var id: int=unit.instance_id
		if unit.source_state!=1 or unit.limits.hp<=0 or s.phases.has(id) or unit.get("summon_phase","")!="":continue
		var mode: int=unit.get("ai_strategy",STATIONARY)
		if unit.has("ai_target"):
			var target: Dictionary=s.find_unit(unit.ai_target)
			if unit.target!=unit.ai_target:
				unit.erase("ai_target")
			elif mode==STANDBY or not s._admitted(unit,target) or not _seen_by_allies(s,target) or (mode==STATIONARY and not _in_mask(s,unit.cell,target.cell,unit.combat.attack_range)) or (target.side==unit.side and target.limits.hp*100>=91*target.limits.hp_max):
				unit.target=-1
				unit.path=[]
				unit.destination=Vector2i(-1,-1)
				unit.erase("ai_target")
			elif not unit.path.is_empty() and (mode==STATIONARY or (mode==DEFENSIVE and not _in_mask(s,unit.ai_base,unit.path[0],unit.combat.attack_rate))):
				unit.path=[]
				unit.destination=Vector2i(-1,-1)
		if mode==STANDBY or unit.target>=0 or not unit.path.is_empty() or s.elapsed%30!=0:continue
		var target_id:=_pick_student_target(s,unit,mode)
		if target_id>=0:
			unit.ai_target=target_id
			unit.target=target_id


func limit_chase(s, unit: Dictionary, route: Array[Vector2i]) -> Array[Vector2i]:
	# 47DEC0 / 47D010 stop an autonomous defensive step beyond the
	# unit's own 4DDBB0 sight mask around the guard base.
	if unit.get("ai_strategy",STATIONARY)!=DEFENSIVE:return route
	for i in route.size():
		if not _in_mask(s,unit.ai_base,route[i],unit.combat.attack_rate):return route.slice(0,i)
	return route


func _show(s, sub: int, block := 0) -> void:
	pending = sub
	shown[Vector2i(block,sub)] = true
	s._event_pages = s._pages(sub,block)
	if block == 1 and sub == 1:
		# First visit, source byte 0 reports whether both flanking towers are held.
		var towers: bool = s.find_unit(1245).side == 0 and s.find_unit(1244).side == 0
		var start := 0x488e if towers else 0x4578
		var end := 0x4a2c if towers else 0x4764
		s._event_pages = s._event_pages.filter(func(page): return page[0].offset >= start and page[0].offset < end)
	s._event_index = 0
	s._ending_phase = "event20"
	s._accumulator = 0.0

func finish_event(s) -> void:
	if pending == 24:
		if patrols:
			# T0001/24 opcode 133 replaces active groups 0..8 with route 9.
			for enemy in s.units:
				if enemy.side==5 and enemy.source_state==1:
					enemy.route_id=9
					enemy.waypoint=0
					enemy.path=[]
		s._spawn_group(9,Vector2i(32,94),3)
		if wave_index >= 4: finish_due = s.elapsed + 1800
	elif pending == 27:
		retreating = true
		if patrols:
			for u in s.units:
				if u.side==5:
					u.path=[]
					u.guard_target=-1
		finish_due = s.elapsed + 300
	pending = 0
	s._ending_phase = "active"

func advance(s) -> void:
	if student_ai:_advance_student_orders(s)
	const TIMES := [3600,7200,12600,16200]
	const CENTERS := [Vector2i(3,94),Vector2i(60,78),Vector2i(20,94),Vector2i(32,94)]
	if wave_index < TIMES.size() and s.elapsed >= TIMES[wave_index]:
		s._spawn_group(5+wave_index,CENTERS[wave_index],3)
		wave_index += 1
		if wave_index == 4 and gate_breached: finish_due = s.elapsed + 300
	if not gate_breached and not retreating and s.elapsed >= 19800:
		_show(s,27)
		return
	if s.frame % 12 != 0: return
	if patrols:_guard_fort(s)
	for u in s.units:
		if u.side != 5 or u.category != 5 or u.source_state != 1 or u.limits.hp <= 0 or u.character_id >= 387: continue
		if s._on_region(u,"2") or (retreating and s._on_region(u,"3")):
			if s._on_region(u,"2"): penetrations += 1
			else: escaped += 1
			u.source_state = 2
			u.limits.hp = 0
			u.path = []
			s.phases.erase(u.instance_id)
			continue
		if retreating and u.path.is_empty():
			var cells: Array = s.catalog.regions["3"]
			for offset in range(cells.size()):
				var i: int = cells[(u.instance_id+offset)%cells.size()]
				var goal := Vector2i(i%s.field_width,i/s.field_width)
				var path: Array = s.attack_paths.route(u.cell,goal,0,u.movement_type,s.units)
				if not path.is_empty():
					u.path = path
					u.destination = goal
					break

func result(s, unavailable: bool) -> int:
	if s._ending_phase != "active": return -1
	for id in [1249,1248,1247]:
		var gate: Dictionary = s.find_unit(id)
		if not shown.has(Vector2i(0,29)) and gate.source_state == 1 and gate.limits.hp < 200:
			_show(s,29)
			return -1
	for id in [1249,1248,1247]:
		var gate: Dictionary = s.find_unit(id)
		if gate.source_state in [2,3,4] and not gate_breached and not retreating:
			gate_breached = true
			_show(s,24)
			return -1
	if not shown.has(Vector2i(0,25)) and s.find_unit(1246).side == 0:
		_show(s,25)
		return -1
	if not shown.has(Vector2i(0,26)) and (s.find_unit(1245).side == 0 or s.find_unit(1244).side == 0):
		_show(s,26)
		return -1
	if not shown.has(Vector2i(1,1)) and s.controlled_units().any(func(u): return s._on_region(u,"1")):
		_show(s,1,1)
		return -1
	if penetrations > 0 and not shown.has(Vector2i(1,2)):
		_show(s,2,1)
		return -1
	if unavailable: return 14
	if finish_due < 0 or s.elapsed < finish_due: return -1
	for u in s.units:
		if u.side == 5 and u.character_id not in range(387,405) and u.source_state in [1,3]: return -1
	if penetrations > 0: return 11
	for id in [1249,1248,1247,1246,1245,1244]:
		var object: Dictionary = s.find_unit(id)
		if object.side != 0 or object.source_state in [2,3,4]: return 8
	return 2 if s._own_casualties == 0 else 5
