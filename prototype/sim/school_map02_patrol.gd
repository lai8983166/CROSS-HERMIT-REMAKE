extends RefCounted
## MAP02 opening action 2 and free patrols (action 23).
const Turns := preload("res://sim/school_map44_patrol.gd")
const Move := preload("res://sim/school_map44_move.gd")
var rolls := Turns.Rolls.new()
var members := []
var waiting := {}
var lost_sight := {}
var sentries := {}
var periods := {}
var homes := {}
var due := {}
var finishing := {}
var scanned := {}
var handled := {}
var pursuit


func start(s) -> void:
	if s.departure.get("map02_pursuit",false):
		pursuit=preload("res://sim/school_map02_pursuit.gd").new()
	for unit in s.units:
		var id: int = unit.instance_id
		if unit.source_state != 1: continue
		if not unit.controllable:
			# Chests and walls open in action 28. Other active slots,
			# including neutral occupants, share the action 2 draw stream.
			if unit.character_id in [405,406,412]: continue
			waiting[id] = 1
			var slot := str(s.reserves[id].work_index)
			if s.departure.get("map02_sentry",false) and s.two_mission.roam.has(slot) and unit.job==383 and unit.combat.attack_id==483 and unit.combat.movement_rate==0:
				# The immobile guard shares the action 2 wake-up stream, then
				# enters action 19. Keep the generic two-clock AI off this slot.
				sentries[id]=true
				pursuit.active[id]=0
				unit.guard_search_count=0
				unit.sentry_action=1
				unit.sentry_started=1
			if s.two_mission.roam.has(slot) and unit.combat.movement_rate > 0:
				var timing: Array = s.two_mission.roam[slot]
				periods[id] = Vector2i(timing[0],timing[1])
				if String(s.reserves[id].record_hex).hex_decode()[0x9f]==1: homes[id]=unit.cell
		members.append(id)
	members.sort()


func _turn(s, unit: Dictionary, clock: int) -> void:
	var id: int = unit.instance_id
	var facing := Turns.FACINGS.find(unit.facing)
	var step: Vector2i = Turns.STEPS[Turns.TURNS[rolls.randi()%3][facing]]
	var goal := Move.patrol_goal(s,unit,step)
	if goal == unit.cell:
		# 4773A4 draws again, clears the timer, then waits for age > 180.
		rolls.randi()
		s._visual(unit,"idle")
		due[id] = clock+182
		return
	due.erase(id)
	unit.destination = goal
	unit.path = Move.Fine.raster(unit.cell,goal)
	s.player_ground_orders.orders[id] = {"path":unit.path,"length":unit.path.size(),
		"switches":{},"delay":2,"patrol_timing":periods[id],"walked":0,"patrol_facing":step,"roaming":true}


func _outside_home(s, u: Dictionary, order: Dictionary) -> bool:
	var id: int = u.instance_id
	if not homes.has(id) or order.delay>0 or order.get("rest",0)>0 or u.destination==homes[id]: return false
	return not s.student_orders._in_mask(s,u.cell,homes[id],u.combat.attack_rate)


func _return_home(s, u: Dictionary) -> void:
	# 47E0F4 checks the opening sight mask before a step. 476BF3
	# reinstalls movement after sixty clocks without drawing another turn.
	var id: int = u.instance_id
	var goal: Vector2i = homes[id]
	var order: Dictionary = s.player_ground_orders.plan(s,u,goal,s._blocked(id),[goal])
	if order.is_empty() or order.path.is_empty():
		s.player_ground_orders.orders[id].delay=60
		return
	order.merge({"roaming":true,"patrol_timing":periods[id],"walked":0})
	order.delay=62
	u.destination=goal
	u.path=order.path
	s.player_ground_orders.orders[id]=order


func _sentry(s,u: Dictionary,clock: int) -> void:
	var id: int=u.instance_id
	if s.phases.has(id):
		pursuit.advance(s,u,clock)
		if not s.phases.has(id):pursuit.active[id]=0
		return
	if clock<due[id]:return
	if pursuit.active[id]>0:
		var target: Dictionary=s.find_unit(u.target)
		if clock==pursuit.active[id] and s._admitted(u,target):
			# Action 6 snapshots the foot, then uses phase 18 for mode 2.
			pursuit.requests[id]=s.two_mission._fixed_foot(s,target)/65536
			return
		if s._admitted(u,target) and s.student_orders._in_mask(s,u.cell,target.cell,u.combat.attack_range):
			pursuit._attack(s,u,target,clock)
			return
		# Outside reach, phase 18 advances the scan and requests action 15.
		# Keep +4EE, but action 19 searches afresh after the transition.
		u.guard_search_count=(u.guard_search_count+1)%s.two_mission.interval(s,id)
		pursuit.requests.erase(id)
		pursuit.active[id]=0
		due[id]=clock+2
		return
	# 4776E7 selects action 1 on entry. 47770A switches once after
	# 180 clocks in action 19, including its first animation update.
	if clock==due[id]:
		u.sentry_action=1
		u.sentry_started=clock
	elif u.sentry_action==1 and clock-u.sentry_started>=180:
		u.sentry_action=24
		u.sentry_started=clock
	var found: int=s.two_mission.guard_target(s,u,1,null,true)
	if found>=0:
		u.target=found
		pursuit.begin(u,clock)


func advance(s) -> void:
	handled.clear()
	scanned.clear()
	var move: Move = s.player_ground_orders
	for clock in range(s.elapsed-1,s.elapsed+1):
		for id: int in members:
			var u: Dictionary = s.find_unit(id)
			if u.get("source_state",0)!=1 or u.limits.hp<=0: continue
			if u.controllable:
				if pursuit and pursuit.stopped(s,u,clock): continue
				if move.orders.has(id) and move._advance(s,u,move.orders,1): handled[id]=true
				continue
			# After losing sight, +4EE still contains the old target. Keep
			# ownership of the slot until action 23 finds a new target.
			var lost:=lost_sight.has(id)
			if sentries.has(id) and not waiting.has(id):
				handled[id]=true
				scanned[id]=true
				_sentry(s,u,clock)
				continue
			if pursuit and pursuit.active.has(id) and not lost and not sentries.has(id):
				handled[id]=true
				scanned[id]=true
				pursuit.advance(s,u,clock)
				continue
			if waiting.has(id):
				if periods.has(id) or sentries.has(id): scanned[id]=true
				var age: int=clock-waiting[id]
				if age<=0:
					if lost:s._visual(u,"idle")
					continue
				var threshold: int = 60 if u.side<4 else 30+20*(rolls.randi()%10)
				if age>threshold:
					waiting.erase(id)
					if periods.has(id) or sentries.has(id): due[id]=clock+2
				continue
			if not periods.has(id) or (u.target>=0 and not lost) or s.phases.has(id): continue
			scanned[id]=true
			if not move.orders.has(id) and not finishing.has(id):
				if clock>=due.get(id,0): _turn(s,u,clock)
				# 47765C enters phase 2 on the successful turn itself.
				if not move.orders.has(id): continue
			# 477494 checks sight before taking this clock's movement step.
			var found: int=s.two_mission.guard_target(s,u,1,null,lost)
			if found>=0:
				u.target=found
				lost_sight.erase(id)
				handled[id]=true
				finishing.erase(id)
				move.orders.erase(id)
				u.path=[]
				u.destination=Vector2i(-1,-1)
				if pursuit and (u.combat.attack_id==401 or s.departure.get("map02_shared_chase",false)):
					pursuit.begin(u,clock)
				continue
			# 47DBD0 returns 1 at the foot. 476C55 switches to phase 3,
			# so one more search precedes 47D830 reporting completion.
			if finishing.erase(id):
				due[id]=clock+1
				continue
			handled[id]=true
			if _outside_home(s,u,move.orders[id]):
				_return_home(s,u)
				continue
			var order: Dictionary=move.orders[id]
			# A hostile entering the next cell during a patrol step makes
			# 47DEC0 return 4. Action 23 chooses another ray next clock.
			if s.departure.get("map02_blocked_turn",false) and order.has("patrol_facing") and order.delay==0 and order.get("rest",0)==0 and not u.path.is_empty():
				var occupant: Dictionary=s.at_cell(u.path[0])
				if not occupant.is_empty() and occupant.side!=u.side and s._blocked(id).has(u.path[0]):
					move.orders.erase(id)
					u.path=[]
					due[id]=clock+1
					continue
			move._advance(s,u,move.orders,1)
			if u.path.is_empty(): finishing[id]=true
			elif move.orders[id].get("rest",0)>0: s._visual(u,"idle")
