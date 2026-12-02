extends RefCounted
## MAP01 opening enemies use the same ground-order allocator as the party.
const Rolls := preload("res://sim/school_native_battle_rng.gd")
const Move := preload("res://sim/school_map44_move.gd")
var rolls := Rolls.new()
var actors := {}
var waiting := {}
var members := []
var handled := {}


func start(s) -> void:
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/school_map01_patrol_ai.json")).work_ai
	for unit in s.units:
		var id: int = unit.instance_id
		if unit.source_state != 1: continue
		if not unit.controllable and unit.character_id not in range(411,415):
			waiting[id] = true
		if unit.controllable or waiting.has(id): members.append(id)
		var source: Dictionary = s.source_actors.get(id,{})
		var slot := str(source.get("work_index",-1))
		if not rows.has(slot): continue
		var ai := String(rows[slot]).hex_decode()
		var record := String(source.record_hex).hex_decode()
		actors[id] = {"period":Vector2i(ai.decode_s32(4),ai.decode_s32(8)), "route":record[0xa2],
			"index":0, "decide":-1, "plan":-1, "resume":-1}
	members.sort()


func _order(s, u: Dictionary, state: Dictionary, clock: int) -> void:
	var route: Array = s.one_mission.ROUTES[state.route]
	var index: int = state.index
	var entry: Vector3i = route[index]
	var goal := Vector2i(entry.x,entry.y)
	# Action 16 tests 43C1D0's radius-three mask only after movement completes.
	if s.student_orders._in_mask(s,u.cell,goal,3):
		if state.resume<0 and entry.z>0:
			state.resume=clock+1+entry.z
			state.decide=-1
			return
		state.index=(index+1)%route.size()
		entry=route[state.index]
		goal=Vector2i(entry.x,entry.y)
	state.decide=-1
	state.resume=-1
	state.plan=clock+3
	u.destination=goal


func _advance_actor(s, u: Dictionary, state: Dictionary, clock: int) -> void:
	var id: int = u.instance_id
	if (state.resume>=0 and clock>=state.resume) or (state.decide>=0 and clock>=state.decide): _order(s,u,state,clock)
	if state.plan>=0 and clock>=state.plan:
		state.plan=-1
		var goal: Vector2i = u.destination
		var plan: Dictionary = s.player_ground_orders.plan(s,u,goal,s._blocked(id))
		if plan.is_empty() or plan.path.is_empty():
			state.decide=clock+1
			return
		plan.requested_cell=goal
		plan.patrol_timing=state.period
		plan.walked=0
		plan.delay=0
		u.path=plan.path
		s.player_ground_orders.orders[id]=plan
		return
	if s.player_ground_orders.orders.has(id) and s.player_ground_orders._advance(s,u,s.player_ground_orders.orders,1):
		handled[id]=true
		if u.path.is_empty():state.decide=clock+2


func advance(s) -> void:
	handled.clear()
	for clock in range(s.elapsed-1,s.elapsed+1):
		for id: int in members:
			var u: Dictionary = s.find_unit(id)
			if u.get("source_state",0)!=1 or u.limits.hp<=0:continue
			if waiting.has(id):
				if clock<=1:continue
				# Action 2 phase 2 draws once per live nonhuman slot, each clock.
				var threshold: int = 60 if u.side<4 else 30+20*(rolls.randi()%10)
				if clock-1>threshold:
					waiting.erase(id)
					if actors.has(id):actors[id].decide=clock+2
				continue
			if u.controllable:
				if s.player_ground_orders.orders.has(id) and s.player_ground_orders._advance(s,u,s.player_ground_orders.orders,1):
					handled[id]=true
			elif actors.has(id) and u.get("guard_target",-1)<0 and not s.phases.has(id):
				handled[id]=true
				_advance_actor(s,u,actors[id],clock)
