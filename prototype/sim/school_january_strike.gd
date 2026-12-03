extends RefCounted

static var data: Dictionary={}


static func catalog() -> Dictionary:
	if data.is_empty():
		var raw:=FileAccess.get_file_as_string("res://assets/school_january_strike/catalog.json").replace("\r\n","\n")
		if raw.sha256_text()=="da35334b2e122fe46706c7dd166cc013c3e4f2fee06161b9cca200b60b495a17":
			data=preload("res://sim/school_combat_limits.gd")._source_numbers(JSON.parse_string(raw))
	return data


static func hit(s,caster: Dictionary,target: Dictionary) -> void:
	var attack:Dictionary=s._packet(caster)
	var row:=String(catalog().row).hex_decode()
	var strength:int=caster.input.attributes[0]
	attack.power+=row.decode_s16(32)+int(strength*row.decode_s16(34)/100)
	attack.power_range+=row.decode_s16(36)+int(strength*row.decode_s16(38)/100)
	var radius:int=row[22]
	var mask:=String(s.catalog.spells.masks[str(radius)]).hex_decode()
	for enemy in s.units:
		if enemy.side!=5 or enemy.source_state!=1 or enemy.limits.hp<=0:continue
		var delta:Vector2i=(enemy.cell-target.cell).abs()
		if delta.x>radius or delta.y>radius or mask[(radius+delta.y)*(2*radius+1)+radius+delta.x]==0:continue
		var presentation := {}
		var damage:=preload("res://sim/school_attack_inputs.gd").damage(attack,s._packet(enemy),s.rng,false,presentation)
		var delay:int=10+s.rng.randi()%30
		# 482D60 selects the weapon's reaction variant after the delay roll.
		# The historical battle stream omits this cosmetic draw.
		var appearance := RandomNumberGenerator.new()
		appearance.seed = s.rng.seed
		appearance.state = s.rng.state
		var variant := int(appearance.randi() % 5)
		var reaction := int(presentation.get("reaction", 0))
		if enemy.instance_id==target.instance_id:
			_show_hit(s, caster, enemy, damage, reaction, variant)
			s._statue_damage(caster,enemy,damage)
		else:
			s.january_strike_impacts.append([s.elapsed+delay,caster.instance_id,enemy.instance_id,damage,reaction,variant])


static func _show_hit(s, caster: Dictionary, enemy: Dictionary, damage: int, reaction: int, variant: int) -> void:
	var event: Dictionary = s._show_damage(enemy, 2, damage, reaction)
	# _update_summoning runs before the battle increments its displayed frame.
	event.frame = s.frame + 1
	event.weapon_attack = caster.combat.attack_id
	event.variant = variant


static func advance(s) -> void:
	for impact in s.january_strike_impacts.duplicate():
		if s.elapsed<impact[0]:continue
		s.january_strike_impacts.erase(impact)
		var target:Dictionary=s.find_unit(impact[2])
		if target.is_empty() or target.source_state!=1 or target.limits.hp<=0:continue
		var caster:Dictionary=s.find_unit(impact[1])
		var was_full:bool=target.limits.hp==target.limits.hp_max
		if impact.size()==6:
			_show_hit(s, caster, target, impact[3], impact[4], impact[5])
		if impact.size()==5 and impact[3]>=0 and impact[4] in [2,3]:
			s.unit_voice_event.emit(target,106+int(impact[4]))
		s._statue_damage(caster,target,impact[3])
		if target.limits.hp==0 and s.departure.get("native_movement_version",0)>=48:
			target.defeat_impact_clock=impact[0]
		if was_full and target.limits.hp>0 and target.limits.hp<target.limits.hp_max and s.departure.get("native_movement_version",0)>=27:
			# 472370 counts the injury clock. Recovery for this two-clock frame
			# already ran while HP was full, before the queued impact was applied.
			target.recovery_clock[0]=clampi(s.elapsed-impact[0]+1,1,2)
		if impact.size()==5 and impact[4]==3 and target.limits.hp>0 and s.departure.get("native_movement_version",0)>=7:
			s.map44_attack.interrupt(s,caster,target,impact[0])
