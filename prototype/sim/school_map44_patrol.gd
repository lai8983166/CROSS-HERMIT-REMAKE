extends RefCounted
const Timeline := preload("res://sim/anim_timeline.gd")
## Opening 476250 idle decisions and the first 4771D0 patrol, in controller slot order.
const Rolls := preload("res://sim/school_native_battle_rng.gd")
const Move := preload("res://sim/school_map44_move.gd")
# MAP44 opening roaming templates, +18h moving ticks and +1Ch resting ticks.
const PERIODS := {1131:Vector2i(280,45),1132:Vector2i(240,45),1133:Vector2i(300,45),
	1135:Vector2i(70,60),1136:Vector2i(60,60),1137:Vector2i(30,60),1138:Vector2i(50,60),
	1139:Vector2i(60,60),1141:Vector2i(70,60),1142:Vector2i(60,60),1143:Vector2i(30,60),
	1144:Vector2i(50,60),1145:Vector2i(60,60)}
# 4771D0 indexes one of three direction tables by the current keypad facing.
const FACINGS := ["","SW","S","SE","W","","E","NW","N","NE"]
const TURNS := [[0,4,1,2,7,0,3,8,9,6],[0,2,3,6,1,0,9,4,7,8],[0,9,8,7,6,0,4,3,2,1]]
const STEPS := [Vector2i.ZERO,Vector2i(-1,1),Vector2i.DOWN,Vector2i(1,1),Vector2i.LEFT,
	Vector2i.ZERO,Vector2i.RIGHT,Vector2i(-1,-1),Vector2i.UP,Vector2i(1,-1)]
const FIRST_WAVE_PERIODS := {1187:Vector2i(500,45),1188:Vector2i(600,30),1189:Vector2i(500,45),
	1190:Vector2i(600,30),1191:Vector2i(500,45),1192:Vector2i(600,30)}
## MAP44 role 341 template walk/rest periods at +18h/+1Ch.
const WAVE_341_PERIODS := {1181:Vector2i(240,45),1182:Vector2i(240,45),1183:Vector2i(240,30),
	1184:Vector2i(300,30),1185:Vector2i(300,30),1186:Vector2i(300,30),
	1193:Vector2i(300,60),1194:Vector2i(300,30),1195:Vector2i(300,45),
	1196:Vector2i(600,30),1197:Vector2i(600,30),1198:Vector2i(600,45),
	1199:Vector2i(600,30),1200:Vector2i(600,45),1201:Vector2i(600,30),
	1205:Vector2i(300,30),1206:Vector2i(300,60),1207:Vector2i(300,30),
	1208:Vector2i(300,60),1209:Vector2i(300,30),1210:Vector2i(300,45),
	1211:Vector2i(300,30)}

func is_wave_patrol(id:int) -> bool:
	return FIRST_WAVE_PERIODS.has(id) or (WAVE_341_PERIODS.has(id) and periods.has(id))

var periods := PERIODS.duplicate()
var rolls:=Rolls.new()
var ordered:Array=[]
var waiting:Dictionary={}
var shared_targets:Dictionary={}
var guard_recovery:Dictionary={}
var lost_target_idle:Dictionary={}
var due:Dictionary={}
var started_rays:Dictionary={}
var idle_epoch:Dictionary={}
var summon_idle_from:Dictionary={}
var next_search:Dictionary={}
var locked:Dictionary={}
var close_request:Dictionary={}
var remaining_search:Dictionary={}
var range_entry:Dictionary={}
const SEARCH_PERIOD:=60 # MAP44 attack-442 templates, AI record +0Ch

func acquire_students(s) -> void:
	# Action 19 scans on the student AI's 30-clock counter (47A920).
	for unit in s.controlled_units():
		if s.student_orders and s.student_orders.manages(unit):continue
		if unit.side!=0 or unit.source_state!=1 or unit.limits.hp<=0 or unit.target>=0 or not unit.path.is_empty() or s.phases.has(unit.instance_id):continue
		if s.aimed_skills.has(unit.instance_id) or s.other_field_casts.has(unit.instance_id) or unit.get("heavy_hit_active",false):continue
		if s.field_spell.get("caster",-1)==unit.instance_id or s.healing_spell.get("caster",-1)==unit.instance_id:continue
		if s.departure.native_movement_version>=69 and unit.has("student_guard_target"):
			var old:Dictionary=s.find_unit(unit.student_guard_target)
			if old.is_empty() or old.limits.hp<=0:
				# Out-of-range phase 18 returns through action 2 on target loss.
				var wait_clocks:=0 if unit.get("attacked_enemy",-1)==unit.student_guard_target else 62
				unit.guard_idle_until=s.elapsed+wait_clocks
				if s.departure.native_movement_version>=82 and wait_clocks>0 and old.has("defeat_clock"):
					unit.guard_idle_until=old.defeat_clock+66
				unit.next_student_search=unit.guard_idle_until+unit.get("student_scan_remaining",0)
				unit.erase("student_guard_target")
		if s.elapsed<unit.get("guard_idle_until",0):continue
		if unit.has("notified_target"):
			var notified:Dictionary=s.find_unit(unit.notified_target)
			unit.erase("notified_target")
			if s._admitted(unit,notified):
				unit.target=notified.instance_id
				unit.student_guard_target=unit.target
				if s.departure.native_movement_version>=69:
					unit.student_scan_remaining=clampi(unit.get("next_student_search",s.elapsed)-s.elapsed,0,30)
					if s.departure.native_movement_version>=72 and unit.has("notified_clock"):
						# The initial counter expires on the odd half of its Godot frame.
						var due_clock:int=unit.get("next_student_search",s.elapsed)-int(not unit.has("guard_idle_until"))
						unit.student_scan_remaining=clampi(due_clock-unit.notified_clock,0,30)
				unit.notification_clock=s.elapsed
				if s.departure.native_movement_version>=68:unit.notified_enemy=unit.target
				continue
		if s._normal_healer(unit):continue
		if s.elapsed<unit.get("next_student_search",244):continue
		var search_clock:int=s.elapsed
		if s.departure.native_movement_version>=72 and unit.has("guard_idle_until"):
			search_clock=clampi(unit.next_student_search,s.elapsed-1,s.elapsed)
		unit.next_student_search=search_clock+30
		var radius:int=unit.combat.attack_rate
		var mask:PackedByteArray=s.weapon_masks[radius]
		var origin:Vector2i=s.map44_attack._fixed_position(unit)
		var best:int=9223372036854775807
		var chosen:=-1
		for enemy in s.units:
			if enemy.side!=5 or enemy.source_state!=1 or not s._admitted(unit,enemy):continue
			var delta:Vector2i=enemy.cell-unit.cell
			if absi(delta.x)>radius or absi(delta.y)>radius or mask[(delta.y+radius)*(2*radius+1)+delta.x+radius]==0:continue
			var offset:Vector2i=(s.map44_attack._fixed_position(enemy)-origin).abs()
			var cost:int=offset.x+offset.y
			if cost<best or (cost==best and enemy.instance_id<chosen):
				best=cost
				chosen=enemy.instance_id
		if chosen>=0:
			unit.target=chosen
			unit.student_guard_target=chosen
			if s.departure.native_movement_version>=84 and s._distance(unit,s.find_unit(chosen))<=unit.combat.attack_range:
				# The searcher also requests action 6, then enters phases 18, 20 and 22.
				unit.notified_clock=search_clock
				unit.notification_clock=s.elapsed
				unit.notified_enemy=chosen
			if s.departure.native_movement_version>=69:unit.student_scan_remaining=29 if s.departure.native_movement_version>=82 else 30
			if s.departure.native_movement_version>=67:
				# 47B340 mode 1 sends the hostile sighting to allies within mask 15.
				for ally in s.controlled_units():
					if ally.instance_id!=unit.instance_id and ally.side==unit.side and ally.source_state==1 and ally.limits.hp>0 and s._distance(unit,ally)<=15:
						ally.notified_target=chosen
						if s.departure.native_movement_version>=69:
							# A search resumed on this clock can notify later slots immediately.
							var clock:int=s.elapsed if unit.get("guard_idle_until",-1)==s.elapsed else s.elapsed-1
							if s.departure.native_movement_version>=72 and unit.has("guard_idle_until"):clock=search_clock
							if s._participant_ids.find(ally.instance_id)<s._participant_ids.find(unit.instance_id):clock+=1
							ally.notified_clock=clock
				if s.departure.native_movement_version>=70:
					for ally in s.units:
						if ally.character_id==389 and ally.side==unit.side and ally.source_state==1 and ally.limits.hp>0 and s._distance(unit,ally)<=15:
							ally.notified_target=chosen
							if s.departure.native_movement_version>=72:
								ally.notified_sentry_clock=search_clock if unit.has("guard_idle_until") else s.elapsed-1

func guard_target(s,unit:Dictionary) -> int:
	var id:int=unit.instance_id
	if locked.has(id):
		var previous:Dictionary=s.find_unit(locked[id])
		if s._admitted(unit,previous):return locked[id]
		locked.erase(id)
	var search_clock:int=next_search.get(id,-1)
	if not search_due(id,s.elapsed):return -1
	var target:int=s.siege.guard_target(s,unit)
	if target>=0:
		locked[id]=target
		if s.departure.native_movement_version>=25 and unit.combat.attack_id==442 and not periods.has(id):
			# The transition from search to action 6 skips one search-counter increment.
			next_search[id]+=1
			if s._distance(unit,s.find_unit(target))<=unit.combat.attack_range:
				close_request[id]=s.elapsed-(s.elapsed-search_clock)%SEARCH_PERIOD
	return target

func summon_target(s,unit:Dictionary,scan_tick:=-1) -> int:
	var id:int=unit.instance_id
	if waiting.has(id):return -1
	var search_clock:int=next_search.get(id,-1)
	if not search_due(id,s.elapsed if scan_tick<0 else scan_tick):return unit.target
	var nearest:=-1
	var best:=0x7fffffff
	# 47AED0 compares raw 16.16 coordinate differences. Earlier saves used whole pixels.
	var divisor:=1 if s.departure.native_movement_version>=35 else 65536
	var origin:Vector2i=s.map44_attack._fixed_position(unit)/divisor
	for target in s.units:
		if not s._admitted(unit,target):continue
		var point:Vector2i=s.map44_attack._fixed_position(target)/divisor
		if s.departure.native_movement_version>=36 and target.controllable:
			var clocks:int=scan_tick-s.elapsed if scan_tick>=0 else 2-(int(s.elapsed)-search_clock)%SEARCH_PERIOD
			point=s.map44_movement.position_at_search(s,target,clocks)
		var delta:Vector2i=(origin-point).abs()
		var distance:=delta.x+delta.y
		if distance<best:
			best=distance
			nearest=target.instance_id
	# 47B210 accepts the first target freely. AI byte +13h is 50 for these summons.
	if nearest>=0 and unit.target>=0 and nearest!=unit.target:
		if s.rng.randi()%100>=50:return unit.target
	return nearest

func waits_after_target_loss(s,unit:Dictionary) -> bool:
	var id:int=unit.instance_id
	if lost_target_idle.has(id):return true
	if unit.target<0:return false
	var previous:Dictionary=s.find_unit(unit.target)
	# Stationary 442 guards return to action 19 after the victim drops.
	# Their search phase does not roll the roaming action-2 idle threshold.
	if s.departure.native_movement_version>=31 and unit.combat.attack_id==442 and not periods.has(id) and id in ordered:
		if previous.is_empty() or previous.source_state!=1 or previous.limits.hp<=0:
			locked.erase(id)
			return false
	if not previous.is_empty() and previous.source_state==1 and previous.limits.hp>0:
		if s.departure.native_movement_version<19 or not periods.has(id):return false
		# The first wave has AI +14h = 0. 477CAE skips sight loss for this mode.
		if s.departure.native_movement_version>=53 and is_wave_patrol(id):return false
		# 477980 rechecks the chasing actor's sight mask through 47C210.
		var radius:int=s.reserves[id].vision
		var delta:Vector2i=(previous.cell-unit.cell).abs()
		if delta.x<=radius and delta.y<=radius and s.weapon_masks[radius][(radius+delta.y)*(2*radius+1)+radius+delta.x]!=0:return false
	locked.erase(id)
	if s.departure.native_movement_version>=19:due.erase(id)
	# A defeated target enters its inactive state on the following battle update.
	var loss_clock:int=s.elapsed
	if s.departure.native_movement_version>=47 and not previous.is_empty() and previous.limits.hp==0 and previous.source_state==1:
		loss_clock+=2
		if s.departure.native_movement_version>=48:
			loss_clock=clampi(previous.get("defeat_impact_clock",s.elapsed),s.elapsed-1,s.elapsed)+2
	var keep_search:bool=s.departure.native_movement_version>=46 and unit.character_id==324
	if s.departure.native_movement_version>=64 and PERIODS.has(id):keep_search=true
	if keep_search and next_search.has(id):
		# 47A920 increments the search counter only while its action calls it.
		remaining_search[id]=posmod(int(next_search[id])-loss_clock-1,SEARCH_PERIOD)+1
	lost_target_idle[id]=true
	_wait_again(id,loss_clock)
	unit.path=[]
	unit.destination=Vector2i(-1,-1)
	s.map44_movement.orders.erase(id)
	s._visual(unit,"idle")
	return true

func search_due(id:int,elapsed:int) -> bool:
	if not next_search.has(id):return false
	var clock:int=next_search[id]
	if elapsed<clock:return false
	var overdue:int=elapsed-clock
	next_search[id]=clock+SEARCH_PERIOD*(1+int(overdue/SEARCH_PERIOD))
	return overdue%SEARCH_PERIOD<2

# Stationary guards see earlier student slots on each native clock.
func observe_range_entry(s) -> void:
	for id in locked:
		var guard:Dictionary=s.find_unit(id)
		if guard.is_empty() or guard.combat.attack_id!=442 or periods.has(id):continue
		var target:Dictionary=s.find_unit(locked[id])
		if target.is_empty() or not target.controllable or not s._admitted(guard,target):continue
		if s._distance(guard,target)<=guard.combat.attack_range:continue
		range_entry.erase(id)
		for sub in [1,2]:
			var preview:=target.duplicate()
			preview.cell=s.map44_movement.position_at_search(s,target,sub)/65536/Vector2i(32,16)
			if s._distance(guard,preview)<=guard.combat.attack_range:
				range_entry[id]=[target.instance_id,s.elapsed+sub+1]
				break

# 480A60 counts nearby factions each native clock. A queued ownership
# change waits for the current attack to release its busy flag (48EF60).
func _advance_guard_capture(s,guard:Dictionary,clock:int) -> bool:
	var id:int=guard.instance_id
	if guard.capture_target<0:
		var candidate:int=s._capture_candidate(guard)
		var cap:int=s.Progression.capture_hold_limit(guard.side)
		if candidate<0:guard.capture_hold=mini(guard.capture_hold+1,cap)
		else:
			guard.capture_hold-=1
			if guard.capture_hold<=0:guard.capture_target=candidate
	if guard.capture_target<0:return false
	if guard.capture_elapsed<0:
		if guard_recovery.has(id) and clock<guard_recovery[id]:return false
		guard_recovery.erase(id)
		s.phases.erase(id)
		shared_targets.erase(id)
		next_search.erase(id)
		waiting.erase(id)
		guard.capture_elapsed=0
		return true
	guard.capture_elapsed+=1
	if guard.capture_elapsed==s.Progression.capture_transition_ticks(guard.character_id)+1:
		guard.side=guard.capture_target
		guard.capture_target=-1
		guard.capture_elapsed=-1
		guard.capture_hold=s.Progression.capture_hold_limit(guard.side)
		s.siege.capture_candidates.clear()
		_wait_again(id,clock)
	return true

# 47AC80 searches the weapon mask and keeps the first lowest integer HP
# percentage in the active slot list. It returns before hostile notification.
func _wounded_ally(s,guard:Dictionary) -> Dictionary:
	var best:Dictionary={}
	var lowest:=91
	var first_slot:=2147483647
	for ally in s.units:
		if ally.side!=guard.side or not s._admitted(guard,ally):continue
		if s._distance(guard,ally)>guard.combat.attack_range:continue
		var percent:int=ally.limits.hp*100/ally.limits.hp_max
		if percent>90:continue
		var slot:int=s._participant_ids.find(ally.instance_id) if ally.controllable else ally.instance_id
		if percent<lowest or (percent==lowest and slot<first_slot):
			lowest=percent
			first_slot=slot
			best=ally
	return best

# 47A920 scans with the sight mask. 47B2C0 sends a successful target to
# the nearby allied guard, whose next slot update can consume it (+4FCh).
func _guard_495(s,guard:Dictionary,clock:int) -> void:
	var id:int=guard.instance_id
	if guard.source_state!=1 or guard.limits.hp<=0:return
	if s.departure.native_movement_version>=59 and _advance_guard_capture(s,guard,clock):return
	if waiting.has(id):return
	var target:Dictionary={}
	if guard_recovery.has(id):
		if clock<guard_recovery[id]:return
		guard_recovery.erase(id)
		s.phases.erase(id)
		target=s.find_unit(guard.target)
		# Phase 24 restarts action 6 while the victim remains in sight.
		if target.is_empty() or not s._admitted(guard,target) or s._distance(guard,target)>s.reserves[id].vision:
			guard.target=-1
			next_search[id]=clock+31
			if s.departure.native_movement_version>=60:
				# Command 15 hands back to 19 two clocks after losing a target.
				next_search[id]=clock+2+guard.get("guard_scan_remaining",29)
			return
	elif s.phases.has(id):return
	elif shared_targets.has(id):
		if s.departure.native_movement_version>=60:
			# 477795 consumes the notification before 47A920 increments the counter.
			guard.guard_scan_remaining=clampi(next_search.get(id,clock+29)-clock,0,29)
		target=s.find_unit(shared_targets[id])
		shared_targets.erase(id)
	elif next_search.has(id) and clock>=next_search[id]:
		next_search[id]=clock+30
		if s.departure.native_movement_version>=60:guard.guard_scan_remaining=29
		if s.departure.native_movement_version>=60:target=_wounded_ally(s,guard)
		if target.is_empty():
			var radius:int=s.reserves[id].vision
			var mask:PackedByteArray=s.weapon_masks[radius]
			var best:=9223372036854775807
			for enemy in s.units:
				if enemy.side!=5 or not s._admitted(guard,enemy):continue
				# 47A9D0 rejects 469AD0 facilities when the guard's AI +1C is zero.
				if s.departure.native_movement_version>=66 and enemy.character_id in range(387,405):continue
				if clock<=idle_epoch.get(enemy.instance_id,-1)+1 and waiting.has(enemy.instance_id):continue
				var delta:Vector2i=enemy.cell-guard.cell
				if absi(delta.x)>radius or absi(delta.y)>radius or mask[(delta.y+radius)*(2*radius+1)+delta.x+radius]==0:continue
				var offset:Vector2i=(s.map44_attack._fixed_position(enemy)-s.map44_attack._fixed_position(guard)).abs()
				var cost:int=offset.x+offset.y
				if cost<best:
					best=cost
					target=enemy
			if not target.is_empty():
				for ally_id in [1245,1246]:
					if ally_id==id:continue
					var ally:Dictionary=s.find_unit(ally_id)
					if not ally.is_empty() and ally.side==guard.side and s._distance(guard,ally)<=radius:
						shared_targets[ally_id]=target.instance_id
	if target.is_empty() or not s._admitted(guard,target) or s._distance(guard,target)>guard.combat.attack_range:return
	guard.target=target.instance_id
	s._start_attack(guard,target)
	s.phases[id].release_clock=clock+3
	s.phases[id].deadline=s.frame+3
	if s.departure.native_movement_version>=57:
		# The attack clip takes 59 clocks, then record +34h supplies the recovery.
		s.phases[id].release_frames=30
		guard_recovery[id]=clock+3+59+guard.combat.cast_ticks+1
	next_search[id]=clock+30

func advance(s) -> void:
	if s.departure.native_movement_version>=42:observe_range_entry(s)
	if s.elapsed==0:
		for unit in s.units:
			if unit.controllable or unit.source_state!=1 or unit.character_id in range(411,415):continue
			ordered.append(unit.instance_id)
			waiting[unit.instance_id]=true
		ordered.sort()
	if s.departure.native_movement_version<56 and waiting.is_empty() and due.is_empty() and (s.departure.native_movement_version<23 or s.phases.is_empty()):return
	for clock in range(s.elapsed+1,s.elapsed+3):
		if clock<=1:continue
		for id in ordered:
			if s.departure.native_movement_version>=56 and id in [1245,1246]:_guard_495(s,s.find_unit(id),clock)
			if s.departure.native_movement_version>=29 and not s.map44_attack.releases.is_empty():
				s.map44_attack.advance(s,rolls,clock,id)
			if s.departure.native_movement_version>=23 and s.phases.has(id):
				var phase:Dictionary=s.phases[id]
				if phase.get("release_clock",-1)==clock and phase.stage=="cast":
					var caster:Dictionary=s.find_unit(id)
					if caster.limits.hp>0:
						s._hit(caster,s.find_unit(phase.target))
						phase.stage="attack"
						phase.deadline=s.frame+1+phase.release_frames
						caster.visual="attack"
						caster.visual_started_frame=s.frame+1
			# Resolve a live summon's retarget draw before the next slot or clock consumes RNG.
			if s.departure.native_movement_version>=54 and next_search.get(id,-1)==clock and not s.phases.has(id):
				var summon:Dictionary=s.find_unit(id)
				if summon.get("character_id",-1)==324 and summon.source_state==1 and summon.target>=0 and s._admitted(summon,s.find_unit(summon.target)):
					summon.target=summon_target(s,summon,clock)
			if due.get(id,-1)==clock:
				due.erase(id)
				var mover:Dictionary=s.find_unit(id)
				# All opening patrols face south (keypad 2).
				var turn:=rolls.randi()%3
				var facing:=FACINGS.find(mover.facing) if s.departure.native_movement_version>=17 else 2
				var direction:Vector2i=STEPS[TURNS[turn][facing if facing>0 else 2]]
				var goal:=Move.patrol_goal(s,mover,direction)
				if goal!=mover.cell:
					var path:=Move.Fine.raster(mover.cell,goal)
					s.map44_movement.orders[id]={"path":path,"length":path.size(),"switches":{},"delay":3,
						"period":periods[id],"walked":0,"rest":0}
					if s.departure.native_movement_version>=22:
						if started_rays.has(id) or (s.departure.native_movement_version>=51 and is_wave_patrol(id)):
							s.map44_movement.orders[id].delay=clock-s.elapsed+1
						started_rays[id]=true
					if s.departure.native_movement_version>=18:s.map44_movement.orders[id].patrol_facing=direction
					mover.path=path
					mover.destination=goal
				elif s.departure.native_movement_version>=17:
					# The blocked-ray branch draws a delay then clears its timer.
					rolls.randi()
					due[id]=clock+182
					# Action 23 phase 1 waits for the retry without calling 47A920.
					if s.departure.native_movement_version>=52 and is_wave_patrol(id) and next_search.has(id):
						next_search[id]+=182
			if not waiting.has(id):continue
			var unit:Dictionary=s.find_unit(id)
			if unit.is_empty() or unit.source_state!=1 or unit.limits.hp<=0:
				waiting.erase(id)
				continue
			var age:int=clock-idle_epoch.get(id,0)-1
			if age<=0:continue
			var threshold:int=60 if unit.side<4 else 30+20*(rolls.randi()%10)
			if age>threshold:
				if s.departure.native_movement_version>=56 and unit.combat.attack_id==495:next_search[id]=clock+31
				waiting.erase(id)
				if unit.life_kind==2:summon_idle_from[id]=clock+2
				if s.departure.native_movement_version>=49 and (unit.character_id==304 or is_wave_patrol(id)):
					next_search[id]=clock+1+SEARCH_PERIOD
				if s.departure.native_movement_version>=21 and unit.character_id==324:
					next_search[id]=clock+(2 if s.departure.native_movement_version>=22 else 1)+int(remaining_search.get(id,SEARCH_PERIOD))
					remaining_search.erase(id)
				if unit.side==5 and unit.combat.attack_id in [442,489]:next_search[id]=clock+1+SEARCH_PERIOD
				if s.departure.native_movement_version>=16 and PERIODS.has(id):
					next_search[id]=clock+3+int(remaining_search.get(id,SEARCH_PERIOD))
					remaining_search.erase(id)
				if lost_target_idle.has(id):
					lost_target_idle.erase(id)
					if s.departure.native_movement_version>=19 and periods.has(id):due[id]=clock+2
				elif periods.has(id):due[id]=clock+2

func _wait_again(id:int,epoch:int) -> void:
	if id not in ordered:
		ordered.append(id)
		ordered.sort()
	waiting[id]=true
	idle_epoch[id]=epoch

func update_summoner(s,boss:Dictionary,group:int,limit:int,interval:int) -> void:
	for clock in range(s.elapsed-1,s.elapsed+1):
		if clock<summon_idle_from.get(boss.instance_id,2147483647):continue
		match boss.summon_phase:
			"":
				if s.phases.has(boss.instance_id):continue
				boss.summon_clock+=1
				if boss.summon_clock<interval:continue
				boss.summon_clock=0
				if _active_count(s,group)>=limit:continue
				boss.summon_phase="prepare"
				boss.summon_deadline=clock+181
				boss.path.clear()
				boss.destination=Vector2i(-1,-1)
				s._visual(boss,"summon_prepare")
			"prepare":
				if clock<boss.summon_deadline:continue
				boss.summon_phase="animation"
				var clip:Dictionary=s.catalog.skins[boss.skin_key].actions.summon[boss.facing]
				boss.summon_deadline=clock+Timeline.total_ticks(clip)+1
				s._visual(boss,"summon")
			"animation":
				if clock<boss.summon_deadline:continue
				var available:int=limit-_active_count(s,group)
				var occupied:Dictionary={}
				for u in s.units:
					if u.source_state==1:occupied[u.cell]=true
				var ids:Array=s.reserves.keys()
				ids.sort()
				for id in ids:
					if available<=0:break
					var record:=String(s.reserves[id].record_hex).hex_decode()
					if record[0x98]!=group or record[0x96]!=3:continue
					if s._activate(id,boss.cell,s._summon_view(boss),occupied):
						available-=1
						# Job 324 appearance action 18 lasts 64 ticks before idle entry.
						_wait_again(id,clock+(66 if s.departure.native_movement_version>=22 else 67))
				boss.summon_phase=""
				s._visual(boss,"idle")
				summon_idle_from.erase(boss.instance_id)
				# The summoner resumes action 2 and rolls its idle threshold three clocks after placement.
				_wait_again(boss.instance_id,clock+(1 if s.departure.native_movement_version>=45 else 3))

func _active_count(s,group:int) -> int:
	var count:=0
	for u in s.units:
		if u.get("group",-1)==group and u.get("life_kind",0)==3 and u.source_state==1:count+=1
	return count
