extends RefCounted
## MAP02 action 6. The controller runs in work-slot order.
const Inputs := preload("res://sim/school_attack_inputs.gd")
const Motion := preload("res://sim/school_heavy_hit_motion.gd")
var knockback := {}
var active := {}
var stagger := {}
var requests := {}

func begin(u: Dictionary, clock: int) -> void:
	requests.erase(u.instance_id)
	active[u.instance_id]=clock+1

func _resume(s,u: Dictionary,order: Dictionary) -> void:
	# Action 8 restores action 4, which rebuilds the interrupted local leg
	# from the stopped foot. Keep the rest of the original coarse route.
	var cursor: int=order.get("length",order.path.size())-order.path.size()
	for end in order.get("leg_goals",{}):
		if end<=cursor:continue
		var legs: Array=order.leg_goals[end]
		var next: Dictionary=s.player_ground_orders.plan(s,u,u.destination,s._blocked(u.instance_id),legs)
		if not next.is_empty() and not next.path.is_empty():
			next.requested_cell=order.get("requested_cell",u.destination)
			s.player_ground_orders.orders[u.instance_id]=next
			u.path=next.path
			order=next
		break
	order.delay=4

func stopped(s,u: Dictionary,clock: int) -> bool:
	var id: int=u.instance_id
	if not stagger.has(id):
		if u.has("flinch_clock") and (u.visual!="idle" or not s.player_ground_orders.orders.has(id)):
			u.erase("flinch_action")
			u.erase("flinch_clock")
			u.erase("flinch_heavy")
			u.erase("flinch_facing")
		return false
	var age: int=clock-stagger[id]
	# Action 8 holds the foot. Action 9 displaces it and recovers later.
	var heavy:=knockback.has(id)
	if age==1:
		# 478850 chooses action 8 or 9 with the existing entry draw.
		if u.has("pending_flinch_facing"):
			u.facing=u.pending_flinch_facing
			u.erase("pending_flinch_facing")
		u.flinch_heavy=heavy
		u.flinch_action=8 if heavy or s.two_mission.patrol.rolls.randi()%2 else 9
		u.flinch_clock=clock
		u.flinch_facing=u.facing
		if u.visual=="move":s._visual(u,"idle")
	# 478BC0 starts with timer 1. Recheck terrain and occupants at each foot.
	if heavy and age>=2 and age-1<Motion.STEPS.size():
		var source: Dictionary=s.find_unit(knockback[id])
		if not source.is_empty():
			Motion.advance(s,u,s.two_mission._fixed_foot(s,source),age-1)
	if age<(92 if heavy else 62):return true
	knockback.erase(id)
	stagger.erase(id)
	u.erase("heavy_hit_active")
	var order: Dictionary=s.player_ground_orders.orders.get(id,{})
	if not order.is_empty():
		if heavy:
			# Displacement invalidates the old path, including its first step.
			var goal: Vector2i=u.destination
			var next: Dictionary=s.player_ground_orders.plan(s,u,goal,s._blocked(id))
			if next.is_empty() or next.path.is_empty():
				_stop(s,u)
			else:
				next.requested_cell=order.get("requested_cell",goal)
				next.delay=4
				s.player_ground_orders.orders[id]=next
				u.path=next.path
		elif s.departure.get("map02_exchange",false):_resume(s,u,order)
		else:order.delay=3
	return false

func _stop(s,u: Dictionary) -> void:
	s.player_ground_orders.orders.erase(u.instance_id)
	u.path=[]
	u.destination=Vector2i(-1,-1)

func _leave(s,u: Dictionary) -> void:
	_stop(s,u)
	active.erase(u.instance_id)
	requests.erase(u.instance_id)
	s.phases.erase(u.instance_id)
	u.target=-1
	s._visual(u,"idle")

static func sentry_hit(attack: Dictionary,defense: Dictionary,rolls) -> Vector2i:
	# 4826F0 uses one spread draw, no accuracy draw, and strict thresholds.
	var damage:=Inputs.damage(attack,defense,rolls,true)
	return Vector2i(damage,3 if damage>3*defense.mental else 2 if damage>defense.mental else 1)

func _strike(s,u: Dictionary,target: Dictionary,clock: int,phase: Dictionary) -> void:
	var sentry: bool=s.two_mission.patrol.sentries.has(u.instance_id)
	if not s._admitted(u,target):return
	var rolls=s.two_mission.patrol.rolls
	var queued: bool=sentry or s.departure.get("map02_committed_hit",false)
	var hit: Vector2i
	if queued:
		if not phase.has("packet"):return
		hit=phase.packet
	else:
		# Older records checked range again on the recipient's pass.
		if s._distance(u,target)>u.combat.attack_range:return
		hit=Inputs.physical_hit(s._packet(u),s._packet(target),rolls)
	s._apply_damage(u,target,hit.x,hit.y)
	s.combat_feedback.back().frame=s.frame+1
	# 483 uses effect 2013, outside the variant cases at 482E2A.
	if sentry:s.combat_feedback.back().variant=0
	elif hit.y!=0:s.combat_feedback.back().variant=phase.variant if queued else rolls.randi()%5
	var heavy: bool=hit.y==3 and s.departure.get("map02_knockback",false)
	if (hit.y==2 or heavy) and target.limits.hp>0 and not stagger.has(target.instance_id):
		if heavy:
			knockback[target.instance_id]=u.instance_id
			target.native_pixel_fp=s.two_mission._fixed_foot(s,target)
			s.phases.erase(target.instance_id)
		s.unit_voice_event.emit(target,109 if heavy else 108)
		# 478850 turns toward the attacker's projected foot via 46C120.
		var delta: Vector2i=s.two_mission._fixed_foot(s,u)/65536-s.two_mission._fixed_foot(s,target)/65536
		if s.departure.get("map02_exchange",false):target.pending_flinch_facing=s.ground_cast_facing(delta)
		else:target.facing=s.ground_cast_facing(delta)
		target.heavy_hit_active=true
		stagger[target.instance_id]=clock

func _attack(s,u: Dictionary,target: Dictionary,clock: int) -> void:
	_stop(s,u)
	var row:=String(s.source_actors[u.instance_id].record_hex).hex_decode()
	var facing: String
	if requests.has(u.instance_id):
		# 4782AA passes the stored local endpoint to 46C120.
		facing=s.ground_cast_facing(requests[u.instance_id]-s.two_mission._fixed_foot(s,u)/65536)
	else:
		s._face(u,target)
		facing=u.facing
	# 01E signals at age 23 and 50E at age 11. The controller reads
	# owner+9 on its following logic pass.
	var sentry: bool=s.two_mission.patrol.sentries.has(u.instance_id)
	var start:=clock+1
	var end:=start+(41 if sentry else 48 if facing in ["E","W"] else 53)
	s.phases[u.instance_id]={"stage":"cast","target":u.target,"start":start,
		"hit":start+(12 if sentry else 24),"end":end,"finish":end+row.decode_s16(52)}
	# Phase 20 still shows the previous direction until the attack starts.
	if s.departure.get("map02_lost_sight",false):s.phases[u.instance_id].facing=facing
	else:u.facing=facing

func advance(s,u: Dictionary,clock: int) -> void:
	var id: int=u.instance_id
	var target: Dictionary=s.find_unit(u.target)
	if s.phases.has(id):
		var phase: Dictionary=s.phases[id]
		# 477980 calls 47A920 even after the attack commits. Its result
		# cannot replace the committed target from phase 20 onwards.
		u.guard_search_count=(u.guard_search_count+1)%s.two_mission.interval(s,id)
		if u.has("sentry_action"):
			if clock==phase.start:u.sentry_action=7
			elif clock==phase.end:u.sentry_action=15
			elif clock==phase.finish:u.sentry_action=2
			if clock in [phase.start,phase.end,phase.finish]:u.sentry_started=clock
		if clock==phase.start:
			phase.stage="attack"
			if phase.has("facing"):u.facing=phase.facing
			s._visual(u,"attack")
			u.visual_started_frame=s.frame+1
		# 46B760 resolves the signal in 482A30 on this slot's pass. The
		# earlier student slot applies its queued packet on the next pass.
		if clock==phase.hit-1 and s._admitted(u,target):
			var rolls=s.two_mission.patrol.rolls
			if s.two_mission.patrol.sentries.has(id):
				phase.packet=sentry_hit(s._packet(u),s._packet(target),rolls)
			elif s.departure.get("map02_committed_hit",false):
				phase.packet=Inputs.physical_hit(s._packet(u),s._packet(target),rolls)
				if phase.packet.y!=0:phase.variant=rolls.randi()%5
		if clock==phase.hit:_strike(s,u,target,clock,phase)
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
		if s.departure.get("map02_lost_sight",false) and s._admitted(u,target) and s.two_mission.waits_after_loss(s,id):
			# 477D55 requests action 2 without clearing the target or scan
			# age. 476250 starts the wait counter on the following pass.
			_stop(s,u)
			requests.erase(id)
			s.two_mission.patrol.lost_sight[id]=true
			s.two_mission.patrol.waiting[id]=clock+1
			return
		_leave(s,u)
		return
	var entered: int=active[id]
	if clock==entered and s.departure.get("map02_exchange",false):
		# 47BC90 copies the target foot before phase 10 tests range.
		requests[id]=s.two_mission._fixed_foot(s,target)/65536
		return
	if s.student_orders._in_mask(s,u.cell,target.cell,u.combat.attack_range):
		# The pursuit is shared. Only 401 uses the measured melee phases.
		if u.combat.attack_id!=401:
			_stop(s,u)
			active.erase(id)
			requests.erase(id)
			s._visual(u,"idle")
			return
		_attack(s,u,target,clock)
		return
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
		var goal: Vector2i=requests[id]/move.TILE if requests.has(id) else target.cell
		var plan: Dictionary=move.plan(s,u,goal,s._blocked(id))
		if plan.is_empty() or plan.path.is_empty():
			if requests.has(id):begin(u,clock)
			return
		plan.delay=2
		plan.merge({"roaming":true,"patrol_timing":s.two_mission.patrol.periods[id],"walked":0})
		move.orders[id]=plan
		if requests.has(id):requests[id]=goal*move.TILE+move.TILE/2
		u.destination=goal
		u.path=plan.path
	move._advance(s,u,move.orders,1)
	# 478108 goes back to phase 0 after finishing the local route.
	if requests.has(id) and not move.orders.has(id):begin(u,clock)
