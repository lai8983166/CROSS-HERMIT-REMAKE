extends RefCounted

const Return:=preload("res://sim/school_postbattle_return.gd")
const Job:=preload("res://sim/school_job_eligibility.gd")
const LABELS:={9:"装甲与魔法障壁",22:"身体与精神耐性",66:"移动与HP恢复",70:"移动、HP与精神耐性",84:"身体与精神耐性",95:"HP、恢复与攻击速度",108:"HP与装甲",
	3:"HP、闪避与装甲",
	7:"HP、闪避与装甲",
	8:"HP与身体、精神耐性",
	14:"HP、恢复与闪避",

	19:"HP、魔防与精神耐性",
	23:"HP、恢复与攻击速度",

	33:"HP、闪避与装甲",

	43:"攻击速度、闪避与装甲",
	44:"HP与身体、精神耐性",
	47:"攻击速度、移动与闪避",
	48:"HP、装甲与身体耐性",
	55:"HP、魔防与精神耐性",
	56:"HP、移动与装甲",
	61:"HP、恢复与装甲",
	80:"闪避与装甲",

	104:"HP与身体、精神耐性",
	111:"装甲与魔防",
	188:"HP与攻击速度",
	30:"射程与威力",49:"恢复、命中与威力",65:"射程、命中与威力",85:"射程与威力",109:"HP、恢复与威力"}
static var rules:Dictionary={}


static func source() -> Dictionary:
	if rules.is_empty():
		var raw:=FileAccess.get_file_as_string("res://data/school_january_gear.json").replace("\r\n","\n")
		if raw.sha256_text()=="93c496c8be079af622d74e72fe6285052698ce56c47aac727f75618f96f2f0e4":rules=preload("res://sim/school_combat_limits.gd")._source_numbers(JSON.parse_string(raw))
		var extra_raw:=FileAccess.get_file_as_string("res://data/school_january_abyss_gear.json").replace(String.chr(13),"")
		if not rules.is_empty() and extra_raw.sha256_text()=="11a7a3df77debdf8233becffa575d9ef761905bf694989f98a2be7705113d2c6":
			rules.items.merge(JSON.parse_string(extra_raw))
		var weapons:=FileAccess.get_file_as_string("res://data/school_january_abyss_weapons.json").replace(String.chr(13),"")
		if not rules.is_empty() and weapons.sha256_text()=="1248cf1be27f257b4b5507dbff092c5ec6af665f36e2b6373b1ffddde9978a7a":
			rules.items.merge(JSON.parse_string(weapons))
	return rules


static func slot_count(job:int) -> int:
	return source().slots[job] if job>0 and job<31 and not source().is_empty() else 0


static func available(bundle:Dictionary,student:Dictionary,slot:int) -> Array:
	var choices:=[]
	if slot<0 or slot>=slot_count(student.job):return choices
	var jobs:=Job.equipment_rules()
	for item in LABELS:
		if not source().items.has(str(item)):continue
		var flags:int=bundle.item_flags[item-1]
		var type:int=jobs.items[item-1][0]
		if flags&1==0 or ((flags>>8)&15) not in [1,2] or student.level_50<jobs.items[item-1][1] or type not in jobs.classes[student.job-1].item_types:continue
		var used:=0
		for i in student.equipped_items.size():
			var old:int=student.equipped_items[i]
			if i!=slot and old>0 and jobs.items[old-1][0]==type:used+=1
		if used<source().type_limits[type]:choices.append(item)
	return choices


static func equip(before:Dictionary,member:int,item:int,slot:int) -> Dictionary:
	if before.get("phase")!="school_returned" or [before.school.month,before.school.week]!=[13,5]:return {"supported":false,"reason":"gear_requires_january_school"}
	var reason:=Return.validate_planning_roster(before,Return._rules())
	if not reason.is_empty():return {"supported":false,"reason":reason}
	var index:int=before.school.student_ids.slice(0,before.school.student_count).find(member)
	if index<0:return {"supported":false,"reason":"student_not_in_school"}
	var student:Dictionary=before.participants[index]
	if slot<0 or slot>=slot_count(student.job):return {"supported":false,"reason":"invalid_item_slot"}
	var previous:int=student.equipped_items[slot]
	if item==previous:return Return._result(before,"item_unchanged")
	if item!=0 and item not in available(before,student,slot):return {"supported":false,"reason":"item_not_available"}
	var after:=before.duplicate(true)
	if previous>0:after.item_flags[previous-1]=(int(after.item_flags[previous-1])&0xf0ff)|0x100
	if item>0:after.item_flags[item-1]=(int(after.item_flags[item-1])&0xf001)|0x300|((member&0x7f)<<1)
	after.participants[index].equipped_items[slot]=item
	# 4B6690 refreshes inventory and skill markings for the selected job.
	var jobs:=Job.equipment_rules()
	var permitted:Dictionary=jobs.classes[student.job-1]
	for i in after.item_flags.size():
		var flag:int=after.item_flags[i]
		var kind:int=(flag>>8)&15
		if kind not in [1,2,3,4]:continue
		var row:Array=jobs.items[i]
		var allowed:bool=student.level_50>=row[1] and row[0] in permitted.item_types
		after.item_flags[i]=(flag&0xf0ff)|(((1 if kind<=2 else 3)+int(not allowed))<<8)
	preload("res://sim/school_personal_skills.gd")._refresh_skills(after.participants[index],permitted)
	after.growth[index].skill_statuses=after.participants[index].skill_statuses.duplicate()
	return Return._result(after,"item_equipped")


static func modifiers(items:Array) -> Dictionary:
	var total:={"hp":0,"recovery":0,"speed":0,"attack_rate":0,"armor":0,"body":0,"magic_body":0,"magic_resist":0,"evasion":0,"reach":0,"accuracy":0,"power":0,"spread":0}
	for item in items:
		if item==0:continue
		if not source().items.has(str(item)):return {}
		var raw:=String(source().items[str(item)]).hex_decode()
		total.hp+=raw.decode_u16(12)
		total.recovery+=raw.decode_u16(14)
		total.attack_rate+=raw[24]
		total.speed+=raw.decode_u16(26)
		total.evasion+=raw[28]
		total.armor+=raw[29]
		total.body+=raw[30]
		total.magic_body+=raw[31]
		total.magic_resist+=raw[32]
		total.reach+=raw[33]
		total.accuracy+=raw.decode_s16(34)
		total.power+=raw.decode_s16(36)
		total.spread+=raw.decode_s16(38)
	return total
