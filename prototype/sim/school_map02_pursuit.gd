extends RefCounted
## Action 6 for MAP02's roaming job 301. The controller runs in work-slot order.
const Inputs := preload("res://sim/school_attack_inputs.gd")
var active := {}
var stagger := {}

func begin(u: Dictionary, clock: int) -> void:
	active[u.instance_id]=clock+1

func stopped(s,u: Dictionary,clock: int) -> bool:
	var id: int=u.instance_id
	if not stagger.has(id):
		if u.has("flinch_clock") and (u.visual!="idle" or not s.player_ground_orders.orders.has(id)):
			u.erase("flinch_action")
			u.erase("flinch_clock")
			u.erase("flinch_facing")
		return false
	var age: int=clock-stagger[id]
	# Action 8 chooses its flinch on entry, holds the current foot and
	# restores the interrupted ground request after the 61-clock action.
	if age==1:
		# 478850 chooses action 8 or 9 with the existing entry draw.
		u.flinch_action=8 if s.two_mission.patrol.rolls.randi()%2 else 9
		u.flinch_clock=clock
		u.flinch_facing=u.facing
		if u.visual=="move":s._visual(u,"idle")
	if age<62:return true
	stagger.erase(id)
	u.erase("heavy_hit_active")
	var order: Dictionary=s.player_ground_orders.orders.get(id,{})
	if not order.is_empty():order.delay=3
	return false

func _stop(s,u: Dictionary) -> void:
	s.player_ground_orders.orders.erase(u.instance_id)
	u.path=[]
	u.destination=Vector2i(-1,-1)

func _leave(s,u: Dictionary) -> void:
	_stop(s,u)
	active.erase(u.instance_id)
	s.phases.erase(u.instance_id)
	u.target=-1
	s._visual(u,"idle")

func _strike(s,u: Dictionary,target: Dictionary,clock: int) -> void:
	if not s._admitted(u,target) or s._distance(u,target)>u.combat.attack_range:return
	var rolls=s.two_mission.patrol.rolls
	var hit:=Inputs.physical_hit(s._packet(u),s._packet(target),rolls)
	s._apply_damage(u,target,hit.x,hit.y)
	s.combat_feedback.back().frame=s.frame+1
	if hit.y!=0:s.combat_feedback.back().variant=rolls.randi()%5
	if hit.y==2 and target.limits.hp>0 and not stagger.has(target.instance_id):
		s.unit_voice_event.emit(target,108)
		# 478850 turns toward the attacker's projected foot via 46C120.
		var delta: Vector2i=s.two_mission._fixed_foot(s,u)/65536-s.two_mission._fixed_foot(s,target)/65536
		target.facing=s.ground_cast_facing(delta)
		target.heavy_hit_active=true
		stagger[target.instance_id]=clock

func _attack(s,u: Dictionary,target: Dictionary,clock: int) -> void:
	_stop(s,u)
	var row:=String(s.source_actors[u.instance_id].record_hex).hex_decode()
	s._face(u,target)
	# 01e.bin block 0 sets owner+9 at age 23. The controller reads
	# the signal on its following logic pass.
	var start:=clock+1
	var end:=start+(48 if u.facing in ["E","W"] else 53)
	s.phases[u.instance_id]={"stage":"cast","target":u.target,"start":start,
		"hit":start+24,"end":end,"finish":end+row.decode_s16(52)}

func advance(s,u: Dictionary,clock: int) -> void:
	var id: int=u.instance_id
	var target: Dictionary=s.find_unit(u.target)
	if s.phases.has(id):
		var phase: Dictionary=s.phases[id]
		# 477980 calls 47A920 even after the attack commits. Its result
		# cannot replace the committed target from phase 20 onwards.
		u.guard_search_count=(u.guard_search_count+1)%s.two_mission.interval(s,id)
		if clock==phase.start:
			phase.stage="attack"
			s._visual(u,"attack")
			u.visual_started_frame=s.frame+1
		if clock==phase.hit:_strike(s,u,target,clock)
		if clock==phase.end:
			phase.stage="recover"
			s._visual(u,"recover")
			u.visual_started_frame=s.frame+1
			s.unit_voice_event.emit(u,106)
		if clock==phase.finish:
			# Phase 24 requests action 15 on the next pass.
			u.visual="idle"
			u.visual_started_frame=s.frame+1
		if clock>phase.finish:
			_leave(s,u)
			s.two_mission.patrol.due[id]=clock+2
		return
	if not s._admitted(u,target) or not s.student_orders._in_mask(s,u.cell,target.cell,u.combat.attack_rate):
		_leave(s,u)
		return
	if s.student_orders._in_mask(s,u.cell,target.cell,u.combat.attack_range):
		_attack(s,u,target,clock)
		return
	var entered: int=active[id]
	if clock>entered:
		var next: int=s.two_mission.guard_target(s,u,1,s.two_mission.patrol.rolls)
		if next!=u.target:
			_stop(s,u)
			u.target=next
			if next<0:_leave(s,u)
			else:begin(u,clock)
			return
	# Action 6 enters phases 10, 11 and 12 before installing the local route.
	if clock<entered+3:return
	var move=s.player_ground_orders
	if not move.orders.has(id):
		var plan: Dictionary=move.plan(s,u,target.cell,s._blocked(id))
		if plan.is_empty() or plan.path.is_empty():return
		plan.delay=2
		plan.merge({"roaming":true,"patrol_timing":s.two_mission.patrol.periods[id],"walked":0})
		move.orders[id]=plan
		u.destination=target.cell
		u.path=plan.path
	move._advance(s,u,move.orders,1)
