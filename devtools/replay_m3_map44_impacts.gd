extends SceneTree
## Locally replay the original 442 effect packet from the observed pre-impact RNG state.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Attack := preload("res://sim/school_map44_attack.gd")

const CombatRolls := preload("res://sim/school_native_battle_rng.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=3 or FileAccess.get_sha256(args[1])!=args[2]:
		quit(2)
		return
	var capture: Dictionary=Campaign.Sortie.Limits._source_numbers(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
	var campaign := Campaign.new()
	var battle := Campaign.Sortie.new()
	if FileAccess.get_sha256(args[0])!=capture.exported_school_sha256 or not campaign.load_origin(args[0]) or not battle.open(campaign.departure()):
		quit(2)
		return
	if capture.scene!=44 or capture.date!=[13,2] or capture.role!=28 or capture.slot!=0 or capture.columns.slice(21)!=["random_state","random_count","victim_effect_0","victim_effect_1","victim_effect_2"]:
		quit(2)
		return
	var attacker:=battle.find_unit(1134)
	var victim:=battle.find_unit(28)
	var prior:Array=capture.rows[0]
	var pending: Dictionary={}
	var verified:=0
	var stream:=CombatRolls.new()
	var attack:=Attack.new()
	if prior[0]!=0 or prior[22]!=0:
		quit(2)
		return
	for row in capture.rows:
		if row[22]<stream.count or row[22]-stream.count>10000:
			quit(1)
			return
		while stream.count<row[22]:stream.randi()
		if stream.state!=row[21]:
			quit(1)
			return
		if row[17]==22 and prior[17]!=22 and row[18]==0:
			attack.begin(attacker,row[0])
		if row.slice(23)!=prior.slice(23) and row[23]!=0:
			var owner:int=(row[23]>>16)&255
			var receiver:int=row[23]>>24
			if owner!=134 or receiver!=0 or (row[24]&65535)!=442 or attacker.combat.attack_id!=442 or not pending.is_empty():
				quit(1)
				return
			attacker.cell=Vector2i(row[19],row[20])
			victim.cell=Vector2i(row[1],row[2])
			var rolls:=CombatRolls.new()
			rolls.state=prior[21]
			battle.elapsed=row[0]-1
			attack.advance(battle,rolls)
			if not battle.january_strike_impacts.is_empty() or rolls.state!=prior[21]:
				quit(1)
				return
			battle.elapsed=row[0]
			attack.advance(battle,rolls)
			if rolls.state!=row[21] or rolls.count!=row[22]-prior[22]:
				quit(1)
				return
			var impacts:=battle.january_strike_impacts.filter(func(hit):return hit[2]==victim.instance_id)
			if impacts.size()!=1 or impacts[0][1]!=attacker.instance_id:
				quit(1)
				return
			var damage:int=impacts[0][3]
			var delay:int=impacts[0][0]-row[0]
			battle.january_strike_impacts.clear()
			if impacts[0][4]!=3 or damage!=65536-(row[25]>>16) or delay!=(row[23]&65535):
				quit(1)
				return
			pending={"due":row[0]+delay,"before":row[3],"hp":row[3]-damage}
			print("packet ",row[0]," first draw ",prior[22]+1," damage ",damage," delay ",delay)
		if not pending.is_empty() and row[0]<pending.due and row[3]!=pending.before:
			quit(1)
			return
		if not pending.is_empty() and row[0]>=pending.due:
			if row[0]!=pending.due or row[3]!=pending.hp or prior[3]==row[3]:
				quit(1)
				return
			verified+=1
			pending.clear()
		prior=row
	print("verified impacts ",verified," and opening-stream draws ",stream.count)
	quit(0 if verified==2 and pending.is_empty() else 1)
