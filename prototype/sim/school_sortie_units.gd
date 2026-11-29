extends RefCounted
## Current returned-school members and their source-backed attack packets.
const Limits := preload("res://sim/school_combat_limits.gd")


static func project(participant: Dictionary, growth: Dictionary, rules: Dictionary, november := false, december := false, winter := false, unlocked_job := 0, native_school := false, january_gear := false) -> Dictionary:
	var id = participant.get("character_id")
	var jobs := {1:6,2:4,3:10,4:6,9:7,5:4,8:8,6:2,13:10,16:1,17:1}
	if november or december or winter:
		if november:jobs.erase(2)
		jobs.merge({11:9,14:5,15:4,18:4,32:13})
	if december or winter:
		jobs.erase(4)
		jobs.merge({7:8,28:9})
	if winter:
		jobs.merge({4:6,10:1,12:5,19:21,20:11,21:22,22:28,23:8,24:17,25:10,26:29,27:10,29:10,30:9,31:10,33:28})
	if unlocked_job>0 and jobs.has(id):jobs[id]=unlocked_job
	if id not in jobs or growth.get("character_id")!=id or participant.get("job")!=jobs[id] or growth.get("job")!=jobs[id]: return {}
	if participant.get("attributes")!=growth.get("attributes") or participant.get("level_50")!=growth.get("level_50"):return {}
	if not Limits._numbers(growth.get("attributes"),7,0,255) or not Limits._integer(growth.get("level_50"),0,99):return {}
	var bow: bool=id==1 and participant.get("equipped_items")==[189,0,0,0,0,0,0,0]
	var item := String(rules.get("bow189_hex","")).hex_decode()
	if bow and item.size()!=56:return {}
	var gear:Dictionary={}
	if not bow and participant.get("equipped_items")!=[0,0,0,0,0,0,0,0]:
		if not january_gear or not Limits._numbers(participant.get("equipped_items"),8,0,360):return {}
		gear=preload("res://sim/school_january_gear.gd").modifiers(participant.equipped_items)
		if gear.is_empty():return {}
	if not Limits._numbers(participant.get("equipped_skills"),8,0,65535):return {}
	for skill in participant["equipped_skills"]:
		if skill not in [0,2,3,5,11,20,29,31,33,48,55,57,59,75]:return {}
		if not native_school and (winter or november or december) and skill>0 and (participant.get("skill_statuses",[]).size()!=84 or participant.skill_statuses[skill-1]!=6):return {}
		if not (winter or november or december) and id in [6,8,16,17] and skill!=0:return {}
	if not rules.jobs.has(str(jobs[id])):return {}
	var job: Dictionary=rules["jobs"][str(jobs[id])]
	var j := String(job["job_hex"]).hex_decode();var w := String(job["attack_hex"]).hex_decode()
	var attrs: Array=growth["attributes"].map(func(v):return clampi(v,1,135))
	var a: int=attrs[0];var b: int=attrs[1];var sense: int=attrs[2];var vital: int=attrs[3]
	var intellect: int=attrs[4];var body: int=attrs[5];var spirit: int=attrs[6]
	# Original passive callbacks use the raw school attribute before battle clamping.
	var raw_strength:int=growth.attributes[0]
	var iron_wall:bool=3 in participant.equipped_skills
	var iron_armor:int=int(raw_strength*10/100) if iron_wall else 0
	var iron_body:int=int(raw_strength*20/100) if iron_wall else 0
	var vitality:int=20+raw_strength if 5 in participant.equipped_skills else 0
	var hp := clampi(Limits._signed16(int((body*3+a+b+vitality+int(gear.get("hp",0)))*j.decode_u16(6)/100.0)),1,999)
	var mp := clampi(Limits._signed16(int((spirit*3+intellect+vital)*j.decode_u16(10)/100.0)),1,999)
	var family: int=job["family"]
	var stat: int=a if family==0 else b if family==1 else sense if family==2 else vital if family==3 else intellect
	var reach := int(w[18]) if family in [0,1] else int(w[18]+stat*(0.08 if family==2 else 0.1))
	# 4B9DEA uses strength as well as sense for ranged weapon subtype 1.
	if family==2 and participant.get("native_weapon_subtype",0)==1:
		reach=int(w[18]+sense*0.08+a*0.03)
		stat=sense+int(a/10)
	var accuracy := int(w[20]+a*0.5) if family==0 else int(w[20]+b) if family==1 else int(w[20]+sense*0.2) if family==2 else 999
	var variation := clampi(int(w.decode_s16(36)*stat/100)+int(gear.get("spread",0)),0,999)
	# Passive 33 writes the original defense modifiers at +0Ch/+0Eh (4DC390).
	var hermit_ward:bool=33 in participant.equipped_skills
	var school_vital:int=growth.attributes[3]
	var magic_guard:int=2+int(school_vital*5/100) if hermit_ward else 0
	var mental_guard:int=10+int(school_vital*5/100) if hermit_ward else 0
	var projected:={"character_id":id,"job":jobs[id],"movement_type":0,
		"limits":{"hp":hp,"hp_max":hp,"mp":mp,"mp_max":mp},
		"input":{"character_id":id,"job":jobs[id],"attributes":growth["attributes"].duplicate(),"level":growth["level_50"],
			"equipped_items":participant["equipped_items"].duplicate(),"equipped_skills":participant["equipped_skills"].duplicate()},
		"combat":{"character_id":id,"job":jobs[id],"attack_id":job["archetype"],"attack_class":w[5],"target_filter":w[25],
			"attack_rate":clampi(int(j[18]+sense*0.1)+(item.decode_s16(24) if bow else 0),0,32),"movement_rate":clampi(j.decode_s16(20)+int((j.decode_u16(20)>>1)*b/100)+(item.decode_s16(26) if bow else 0),0,999),
			"movement_type":0,"cast_ticks":w.decode_u16(14),"attack_range":clampi(reach+int(gear.get("reach",0)),0,127),"accuracy":clampi(accuracy+int(gear.get("accuracy",0))+(item.decode_s16(34) if bow else 0),0,999),
			"power":clampi(int(w.decode_s16(32)*stat/100)+int(gear.get("power",0))+(variation>>1),0,999),"power_range":variation,
			"evasion":clampi(int(j[26]*b/100+b*0.25)+int(gear.get("evasion",0)),0,255),"armor":clampi(int(j[27]*a/100+a*0.15)+iron_armor+int(gear.get("armor",0)),0,255),
			"body":clampi(int(j[28]+body*0.1+sense*0.05)+iron_body+int(gear.get("body",0)),0,99),"magic_body":clampi(int(j[29]+intellect*0.15)+magic_guard+int(gear.get("magic_body",0)),0,255),
			"magic_resist":clampi(int(j[30]+spirit*0.05+vital*0.1)+mental_guard-iron_armor+int(gear.get("magic_resist",0)),0,99),"mental":clampi(int(hp*0.1),0,999)}}
	if not gear.is_empty():
		projected.combat.movement_rate=mini(999,projected.combat.movement_rate+gear.speed)
		projected.combat.attack_rate=mini(32,projected.combat.attack_rate+gear.attack_rate)
	return projected
