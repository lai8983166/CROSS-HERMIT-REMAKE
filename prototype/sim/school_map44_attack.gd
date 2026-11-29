extends RefCounted
## MAP44 attack 442 uses DxAnim flag 4 and original area dispatch 48ADC0.
const Inputs := preload("res://sim/school_attack_inputs.gd")
# Job 342, action 5 in 09e.bin. All eight directions share these signal clocks.
const HIT_TICK := 23
const COMPLETION_TICK := 41
var releases: Array = []

func begin(unit: Dictionary, clock: int) -> void:
	releases.append({"caster":unit.instance_id,"clock":clock+HIT_TICK})


func advance(session, rng) -> void:
	while not releases.is_empty() and releases.front().clock<=session.elapsed:
		var release: Dictionary=releases.pop_front()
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
			var damage:=Inputs.damage(attack,session._packet(target),rng,false)
			var delay:int=10+rng.randi()%50
			session.january_strike_impacts.append([release.clock+delay,caster.instance_id,target.instance_id,damage])
