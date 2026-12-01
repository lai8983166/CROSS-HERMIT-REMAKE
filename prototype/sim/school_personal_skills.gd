extends RefCounted
## 4AE370 drags a learned skill into a current-job slot. 4B66F0 refreshes
## item availability and the remaining 84 skill statuses for that student.
const Job := preload("res://sim/school_job_eligibility.gd")
const Return := preload("res://sim/school_postbattle_return.gd")
const SHA := "28663fe9659cebbbff20934116e864890e121ce8dc31d039a4967884257db85e"
const COMMAND_SKILLS := [11,20,31,57,59]
const JANUARY_SKILLS := [2,3,5,33,48,55,75]
const TITLES := "res://data/school_purchase_names.json"
static var _titles: Array = []
static var _titles_revision := -1
static var _catalog: Dictionary={}
static var _job_rules: Dictionary={}


static func rules() -> Dictionary:
	if _catalog.is_empty():
		var raw:=FileAccess.get_file_as_string("res://data/school_personal_skills.json").replace(String.chr(13),"")
		if raw.sha256_text()==SHA:_catalog=Return.Roles._integers(JSON.parse_string(raw))
	return _catalog


static func skill_name(skill:int) -> String:
	const Mods := preload("res://sim/mod_loader.gd")
	Mods._ensure()
	if _titles_revision != Mods.revision:
		var parsed = Mods.read_data(TITLES)
		if parsed is Array and parsed.size() == 84:_titles = parsed
		_titles_revision = Mods.revision
	if skill >= 1 and skill <= _titles.size():return _titles[skill-1]
	return ""


static func slot_count(job:int) -> int:
	var source:=rules()
	return source.slots[job] if job>=1 and job<=30 and not source.is_empty() else 0


static func _equipment_rules() -> Dictionary:
	if _job_rules.is_empty():_job_rules=Job.equipment_rules()
	return _job_rules


static func _refresh_skills(student: Dictionary, permitted: Dictionary) -> void:
	var source:=rules()
	var used: Array=[]
	for current in student.equipped_skills.slice(0,slot_count(student.job)):
		if current!=0:used.append(source.families[current])
	for i in student.skill_statuses.size():
		var status:int=student.skill_statuses[i]
		if status not in [2,3,4,5]:continue
		var incompatible:int=source.incompatible[source.families[i+1]]
		var usable:bool=i+1 in permitted.skills and incompatible not in used
		student.skill_statuses[i]=2+status%2+(0 if usable else 2)


static func available(student: Dictionary,january:=false) -> Array:
	var choices: Array=[]
	if student.get("skill_statuses",[]).size()!=84 or student.get("equipped_skills",[]).size()!=8 or slot_count(student.get("job",0))==0:return choices
	var equipment:=_equipment_rules()
	if equipment.is_empty():return choices
	var preview:=student.duplicate(true)
	_refresh_skills(preview,equipment.classes[student.job-1])
	for skill in COMMAND_SKILLS+(JANUARY_SKILLS if january else []):
		if preview.skill_statuses[skill-1]==3:choices.append(skill)
	return choices


static func equip(before: Dictionary,member:int,skill:int,slot:int) -> Dictionary:
	if before.get("phase")!="school_returned":return {"supported":false,"reason":"skill_requires_returned_school"}
	var reason:=Return.validate_planning_roster(before,Return._rules())
	if not reason.is_empty():return {"supported":false,"reason":reason}
	var index:int=before.school.student_ids.slice(0,before.school.student_count).find(member)
	if index<0:return {"supported":false,"reason":"unknown_skill_student"}
	var student:Dictionary=before.participants[index]
	var january:bool=[before.school.month,before.school.week]==[13,5]
	if slot<0 or slot>=slot_count(student.job) or (skill not in COMMAND_SKILLS and not (january and skill in JANUARY_SKILLS)):
		return {"supported":false,"reason":"invalid_skill_slot"}
	if student.equipped_skills[slot]==skill:return Return._result(before,"duplicate")
	if skill not in available(student,january):return {"supported":false,"reason":"skill_not_available"}
	var job_rules:=_equipment_rules()
	if job_rules.is_empty():return {"supported":false,"reason":"invalid_skill_rules"}
	var after:=before.duplicate(true)
	var changed:Dictionary=after.participants[index]
	var previous:int=changed.equipped_skills[slot]
	if previous!=0:changed.skill_statuses[previous-1]=3
	changed.equipped_skills[slot]=skill
	changed.skill_statuses[skill-1]=6
	_refresh_loadout(changed,after.item_flags,job_rules)
	after.growth[index].skill_statuses=changed.skill_statuses.duplicate()
	return Return._result(after,"skill_equipped")


static var _role_rules: Dictionary = {}

static func purchases(bundle: Dictionary, member: int) -> Dictionary:
	if _role_rules.is_empty():
		_role_rules = Return._rules().get("role",{})
	if _role_rules.is_empty():return {}
	var growth := Return._find(bundle.growth, member)
	if growth.is_empty() or Return.Growth._total(growth,_role_rules) >= _role_rules.level_thresholds[-1]:
		return {}
	var prices := {}
	for index in growth.skill_statuses.size():
		if growth.skill_statuses[index] in [1,2,4]:
			var price: int = _role_rules.skills[index].learned_points
			if price <= bundle.school.global_total_511c:
				prices[index+1] = price
	return prices


static func purchase(bundle: Dictionary, member: int, skill: int) -> Dictionary:
	if bundle.get("phase") != "school_returned" or member not in bundle.school.student_ids.slice(0,bundle.school.student_count):
		return {"supported":false,"reason":"unknown_skill_student"}
	var offers := purchases(bundle,member)
	if not offers.has(skill):
		return {"supported":false,"reason":"skill_purchase_unavailable"}
	var after := bundle.duplicate(true)
	var price: int = offers[skill]
	var student := Return._find(after.participants,member)
	var growth := Return._find(after.growth,member)
	student.skill_statuses[skill-1] = 3
	growth.skill_statuses[skill-1] = 3
	student.level_50 = Return.Growth._level(Return.Growth._total(growth,_role_rules),_role_rules.level_thresholds)
	_refresh_loadout(student,after.item_flags,_equipment_rules())
	growth.skill_statuses = student.skill_statuses.duplicate()
	growth.level_50 = student.level_50
	for profile in after.school.member_profiles:
		if profile.member_id == member:
			profile.level_50 = student.level_50
	after.school.global_total_511c -= price
	var ledger: Dictionary = after.get("personal_spending",{})
	ledger[member] = wrapi(int(ledger.get(member,0)) + price,-2147483648,2147483648)
	after.personal_spending = ledger
	return Return._result(after,"skill_purchased")

static func _refresh_loadout(student: Dictionary, item_flags: Array, job_rules: Dictionary) -> void:
	var permitted: Dictionary = job_rules.classes[student.job-1]
	_refresh_skills(student,permitted)
	for i in item_flags.size():
		var flags: int = item_flags[i]
		var kind := (flags >> 8) & 15
		if kind not in [1,2,3,4]:continue
		var item: Array = job_rules.items[i]
		var usable: bool = student.level_50 >= item[1] and item[0] in permitted.item_types
		var next_kind := (1 if kind <= 2 else 3) + int(not usable)
		item_flags[i] = (flags & 0xf0ff) | (next_kind << 8)
