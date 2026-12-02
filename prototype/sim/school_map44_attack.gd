extends RefCounted
## MAP44 attack 442 uses DxAnim flag 4 and original area dispatch 48ADC0.
const Inputs := preload("res://sim/school_attack_inputs.gd")
# Job 342, action 5 in 09e.bin. All eight directions share these signal clocks.
const HIT_TICK := 23
const COMPLETION_TICK := 41
var releases: Array = []
const Motion := preload("res://sim/school_heavy_hit_motion.gd")
var reactions := {}
var staggers := {}

func stagger(unit:Dictionary,clock:int,restart_recovering:bool=false) -> void:
	var id:int=unit.instance_id
	if reactions.has(id):return
	# 478850 clears the busy flag after timer 45, before action 8 completes.
	if staggers.has(id) and (not restart_recovering or clock-int(staggers[id])<=45):return
	unit.heavy_hit_active=true
	staggers[id]=clock+1

# Dispatch the preceding native clock before the next release in this frame.
func draw_before_release(s,clock:int) -> void:
	for id in staggers:
		if staggers[id]!=clock-1:continue
		var unit:Dictionary=s.find_unit(id)
		if unit.limits.hp<=0 or reactions.has(id) or unit.get("drawn_stagger",-1)==staggers[id]:continue
		s.rng.randi()
		unit.drawn_stagger=staggers[id]

func advance_staggers(s) -> void:
	for id in staggers.keys():
		var unit:Dictionary=s.find_unit(id)
		var age:int=s.elapsed-staggers[id]
		if unit.limits.hp<=0 or reactions.has(id):
			if not reactions.has(id):unit.erase("heavy_hit_active")
			staggers.erase(id)
		elif age in [0,1]:
			# 478850 action 8 chooses one of two flinch animations on entry.
			if unit.get("drawn_stagger",-1)!=staggers[id]:s.rng.randi()
			unit.erase("drawn_stagger")
		elif age>=61:
			unit.erase("heavy_hit_active")
			if s.departure.native_movement_version>=70:
				var order:Dictionary=s.map44_movement.orders.get(id,{})
				if order.has("pursuit"):
					# Restored action 6 initializes phases 10, 11 and 12 before stepping.
					if s.departure.native_movement_version>=71:
						unit.path.clear()
						s.map44_movement.orders.erase(id)
						unit.chase_delay=4
						if s.departure.native_movement_version>=75 and unit.has("last_hit_candidate"):
							unit.resume_hit_candidate=unit.last_hit_candidate
							unit.erase("last_hit_candidate")
					else:order.delay+=4
			staggers.erase(id)

func _fixed_position(unit:Dictionary) -> Vector2i:
	var center:Vector2i=(unit.cell*Vector2i(32,16)+Vector2i(16,8))*65536
	var fixed:Vector2i=unit.get("native_pixel_fp",center)
	return fixed if fixed/65536/Vector2i(32,16)==unit.cell else center

func interrupt(s, caster:Dictionary, unit:Dictionary, clock:int) -> void:
	var id:int=unit.instance_id
	var goal:Vector2i=reactions.get(id,{}).get("goal",Vector2i(-1,-1))
	var prior:Dictionary=reactions.get(id,{})
	if s.map44_movement.orders.has(id):
		goal=unit.destination
		prior=s.map44_movement.orders[id]
	unit.native_pixel_fp=_fixed_position(unit)
	s.map44_movement.orders.erase(id)
	unit.path.clear()
	s.phases.erase(id)
	unit.heavy_hit_active=true
	reactions[id]={"begin":clock,"last":0,"goal":goal,"caster":caster.instance_id}
	if prior.has("requested_cell"):reactions[id].requested_cell=prior.requested_cell

func advance_reactions(s) -> void:
	for id in reactions.keys():
		var state:Dictionary=reactions[id]
		var unit:Dictionary=s.find_unit(id)
		if unit.is_empty() or unit.limits.hp<=0:
			unit.erase("heavy_hit_active")
			reactions.erase(id)
			continue
		var age:int=s.elapsed-state.begin
		var caster:Dictionary=s.find_unit(state.caster)
		if not caster.is_empty():
			var source:=_fixed_position(caster)
			for timer in range(maxi(1,state.last),mini(age,Motion.STEPS.size())):
				var candidate:=Motion.next_position(unit.native_pixel_fp,source,timer)
				var cell:=candidate/65536/Vector2i(32,16)
				if cell.x>=1 and cell.y>=1 and s.walkable(cell,unit.movement_type) and not s._blocked(id).has(cell):
					unit.from_cell=unit.cell
					unit.cell=cell
					unit.native_pixel_fp=candidate
		state.last=age
		if age<92:continue
		unit.erase("heavy_hit_active")
		reactions.erase(id)
		if state.goal==Vector2i(-1,-1) or unit.cell==state.goal:continue
		var order:Dictionary=s.map44_movement.plan(s,unit,state.goal,s._blocked(id))
		if not order.is_empty():
			if state.has("requested_cell"):order.requested_cell=state.requested_cell
			unit.path=order.path
			unit.destination=state.goal
			s.map44_movement.orders[id]=order

func begin(unit: Dictionary, clock: int) -> void:
	releases.append({"caster":unit.instance_id,"clock":clock+HIT_TICK})


func advance(session, rng, clock:int=-1, slot_id:int=-1) -> void:
	if releases.is_empty():return
	if clock<0:clock=session.elapsed
	for release in releases.duplicate():
		if release.clock>clock or (slot_id>=0 and release.caster!=slot_id):continue
		releases.erase(release)
		var caster:Dictionary=session.find_unit(release.caster)
		if caster.is_empty() or caster.source_state!=1 or caster.limits.hp<=0:continue
		var attack:Dictionary=session._packet(caster)
		var radius:int=clampi(caster.combat.attack_range,0,32)
		var mask:PackedByteArray=session.weapon_masks[radius]
		# Controller slots put students in departure order and NPCs in ascending work slot.
		var targets:Array=session.units.duplicate()
		var students:Array=session._participant_ids
		targets.sort_custom(func(a,b):
			var left:int=students.find(a.instance_id) if a.controllable else a.instance_id
			var right:int=students.find(b.instance_id) if b.controllable else b.instance_id
			return left<right)
		for target in targets:
			if target.source_state!=1 or target.limits.hp<=0 or target.character_id in [405,406]:continue
			if target.side not in [0,1,2,3,4,6]:continue
			var offset:Vector2i=(target.cell-caster.cell).abs()
			if offset.x>radius or offset.y>radius or mask[(radius+offset.y)*(2*radius+1)+radius+offset.x]==0:continue
			var defense:Dictionary=session._packet(target)
			var impact:Array=[0,caster.instance_id,target.instance_id]
			if session.departure.get("native_movement_version",0)>=6:
				var hit:=Inputs.physical_hit(attack,defense,rng)
				impact.append_array([hit.x,hit.y])
			else:
				impact.append(Inputs.damage(attack,defense,rng,false))
			var delay:int=10+rng.randi()%50
			if session.departure.get("native_movement_version",0)>=20:
				# 482D60 selects a variant for 442's ordinary (2001) and heavy (2007) hit effects.
				if impact[4] in [1,2,3]:rng.randi()
				# 48ADC0 invokes the record's secondary status even on a miss.
				# Status 15 always rolls resistance at 4828A0 before evaluating application.
				var record:=String(session.reserves[caster.instance_id].record_hex).hex_decode()
				if record[0x45]==15:
					rng.randi()
					# Status 15 uses magic resistance and job offset zero (4DFBA0).
					# Its mode 1 always scales duration; 4828A0 rejects durations below 184.
					if session.departure.native_movement_version>=24:
						var duration:int=record.decode_s32(0x48)*(100-defense.magic_resist)/100
						if duration>=184:rng.randi() # 48C850 application chance
			impact[0]=release.clock+delay
			session.january_strike_impacts.append(impact)
