extends RefCounted
## The individual school student preference written by command 13 (48EDA0).
const OFFENSIVE := 0
const DEFENSIVE := 1
const STATIONARY := 2
const STANDBY := 3
const MASK_SHA := "b993825e5a2b2c98f1000c1cedaee9b1fe14fc9539a354194b82e9182b1253be"
static var common_masks:Array[PackedByteArray]=[]
var modern := false
var use_default := false
var has_individual_order := false

func eligible(unit:Dictionary) -> bool:
	return unit.get("controllable",false) and unit.side==0 and unit.source_state==1 and unit.limits.hp>0 and unit.has("input")

func manages(unit:Dictionary) -> bool:
	return eligible(unit) and (use_default or unit.has("ai_strategy"))

func mask(s, radius:int) -> PackedByteArray:
	return s.weapon_masks[radius] if s.weapon_masks.size()==33 else common_masks[radius]

func load_masks(s) -> bool:
	if s.weapon_masks.size()==33 or common_masks.size()==33:return true
	var resource=JSON.parse_string(FileAccess.get_file_as_string("res://data/school_strategy_range_masks.json"))
	if not resource is Dictionary:return false
	var raw:=Marshalls.base64_to_raw(resource.deflate).decompress(48144,FileAccess.COMPRESSION_DEFLATE)
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	if digest.finish().hex_encode()!=MASK_SHA:return false
	for radius in 33:
		var offset:=raw.decode_u32(8+4*radius)
		common_masks.append(raw.slice(offset,offset+(2*radius+1)**2))
	return true

func set_mode(unit:Dictionary,mode:int) -> void:
	unit.ai_strategy=mode
	if mode==DEFENSIVE:unit.ai_base=unit.cell
	if mode==STANDBY:unit.standby_idle_ticks=0
	else:unit.erase("standby_idle_ticks")
	if modern and unit.has("student_guard_target"):
		if unit.target==unit.student_guard_target:unit.ai_target=unit.target
		unit.erase("student_guard_target")

func command(s,id:int,mode:int) -> bool:
	if mode<OFFENSIVE or mode>STANDBY or not s.can_command_student_ai(id):return false
	var unit:Dictionary=s.find_unit(id)
	var previous:int=unit.get("ai_strategy",STANDBY if modern and unit.has("standby_idle_ticks") else STATIONARY)
	if previous==mode or not load_masks(s):return false
	set_mode(unit,mode)
	has_individual_order=true
	s._record_command([18,id,mode])
	return true

func _in_mask(s, a: Vector2i, b: Vector2i, radius: int) -> bool:
	var delta: Vector2i=(a-b).abs()
	if radius<0 or radius>32 or delta.x>radius or delta.y>radius:return false
	return mask(s,radius)[(delta.y+radius)*(2*radius+1)+radius+delta.x]!=0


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
			if modern and not s._admitted(unit,ally):continue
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
		if target.source_state!=1 or target.limits.hp<=0:continue
		if modern:
			# 47A9D0 admits hostile relations 1/2. Chests and bases without
			# the acquisition flag are excluded from the ordinary student scan.
			if target.side not in [1,2,5,6] or target.character_id in range(387,407):continue
		elif target.side!=5 or target.category!=5:continue
		if not s._admitted(unit,target) or not _in_mask(s,unit.cell,target.cell,sight):continue
		if mode==STATIONARY and not _in_mask(s,unit.cell,target.cell,unit.combat.attack_range):continue
		var offset: Vector2=(s.position(unit)-s.position(target)).abs()
		var cost:=offset.x+offset.y
		if cost<best_cost or (cost==best_cost and target.instance_id<best_id):
			best_cost=cost
			best_id=target.instance_id
	return best_id


func advance(s) -> void:
	for unit in s.controlled_units():
		if not manages(unit):continue
		var id: int=unit.instance_id
		if modern and (unit.get("heavy_hit_active",false) or s.aimed_skills.has(id) or s.other_field_casts.has(id) or s.field_spell.get("caster",-1)==id or s.healing_spell.get("caster",-1)==id):continue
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
