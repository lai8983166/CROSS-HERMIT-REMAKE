extends RefCounted
const Return := preload("res://sim/school_native_return.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")
const Record := preload("res://sim/school_battle_record.gd")
const SAVE_DIR := "user://original-school"
const EXTENSION := "chschool"
var origin_path := ""
var state := {}
var rounds: Array = []
var save_path := ""
const CURRENT_VERSION := 112
var save_version := CURRENT_VERSION
var weapon_subtypes := {}
var result_slots := PackedInt32Array()

func load_origin(path: String) -> bool:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()!=0x306d4:return false
	var raw:=file.get_buffer(0x306d4)
	return load_origin_image(raw,path)


func load_origin_image(raw: PackedByteArray, path := "") -> bool:
	var next := Return.from_save(raw)
	if next.is_empty():return false
	# 4A95F0 maps each original student seat into the result task's 5 × 4 grid.
	result_slots.resize(20)
	for seat in 20:
		result_slots[seat]=raw.decode_s16(0x7aaa22-Return.Native.BASE+(seat/4)*28+(seat%4)*2)
	weapon_subtypes.clear()
	for id in next.school.student_ids:
		weapon_subtypes[id]=raw[0x7bc6ac-Return.Native.BASE+int(id)*0x4a0+0x72]
	origin_path=path
	save_version=CURRENT_VERSION
	state=next
	rounds=[]
	save_path=""
	return true


func departure() -> Dictionary:
	var handoff := Return.handoff(state) if not state.is_empty() else {}
	if not handoff.is_empty():
		if save_version>=102:handoff["arrow_impacts"]=true
		if save_version>=103:handoff["magic_ward_impacts"]=true
	if save_version>=90 and Sortie.Map44Move.Regions.GRAPHS.has(handoff.get("prepared",{}).get("adventure_id",0)):
		handoff["native_ground_orders"]=true
		if save_version>=91:handoff["native_student_strategy"]=true
		if save_version>=100:handoff["ward_impacts"]=true
		if save_version>=101:handoff["storm_impacts"]=true
		if save_version>=99:handoff["student_attack_timeline"]=true
		if save_version>=98:handoff["cast_timeline"]=true
		if save_version>=92:handoff["native_equipped_skills"]=true
	if save_version>=97 and handoff.get("date")==[4,2] and handoff.prepared.adventure_id==2:
		handoff["map02_guard_search"]=true
		if save_version>=104:handoff["map02_roam"]=true
		if save_version>=105:handoff["map02_pursuit"]=true
		if save_version>=106:handoff["map02_exchange"]=true
		if save_version>=107:handoff["map02_lost_sight"]=true
		if save_version>=109:handoff["map02_blocked_turn"]=true
		if save_version>=110:handoff["map02_shared_chase"]=true
		if save_version>=111:handoff["map02_committed_hit"]=true
		if save_version>=112:handoff["map02_knockback"]=true
		if save_version>=108:handoff["map02_sentry"]=true
	if save_version>=87 and handoff.get("date")==[4,1]:
		handoff["map01_patrol"]=true
		handoff["record_result_times"]=true
		if save_version>=88:handoff["map01_student_ai"]=true
		if save_version>=89:handoff["map01_ground_orders"]=true
		if save_version>=93:handoff["map01_route_patrol"]=true
		if save_version>=94:handoff["map01_waypoint_checks"]=true
		if save_version>=95:handoff["map01_blocked_orders"]=true
		if save_version>=96:handoff["map01_coarse_replacement"]=true
	if save_version>=2 and handoff.get("date")==[13,2]:handoff["native_movement_version"]=37 if save_version==38 else mini(save_version,86)
	if save_version>=38 and handoff.get("date")==[13,2]:handoff["record_result_times"]=true
	if save_version>=33 and handoff.get("date")==[13,2]:
		for member in handoff.participants:member.native_weapon_subtype=weapon_subtypes[member.character_id]
	return handoff


class Chapter309Reader:
	var pages: Array
	var route: Dictionary
	var cursor := 0
	var choice := -1
	var complete := false

	func _init(source: Dictionary):
		route=source
		pages=source.pre_week

	func question() -> bool:
		return choice<0 and cursor==pages.size()-1

	func select(index: int) -> bool:
		if not question() or index not in [0,1]:return false
		choice=index
		pages=route.choice_pages[index]
		cursor=0
		return true

	func advance() -> bool:
		if complete or question():return false
		if cursor+1<pages.size():cursor+=1
		else:complete=true
		return true


func chapter309(battle: Sortie) -> Dictionary:
	if state.is_empty() or state.school.month!=12 or state.school.week!=1:return {}
	if battle.scene_id!=31 or battle._ending_phase!="summary" or battle.departure!=departure():return {}
	if not battle.native_score.get("supported",false):return {}
	for id in [19,20,21]:
		if state.availability[id]!=1 or not state.school.student_ids.has(id):return {}
	var story := preload("res://sim/school_year_loop.gd").story(12,1)
	return story if story.get("supported",false) else {}


func loot_groups(battle: Sortie) -> Array:
	if battle._ending_phase!="summary" or battle.departure!=departure() or battle.native_score.is_empty():return []
	var loot := Return.loot_result(state.item_flags,battle.scene_id,battle.result_inputs(),battle.native_score.grade_index)
	return loot.get("loot_groups",[])


func settled_result(battle: Sortie, chapter_choice := -1) -> Dictionary:
	if state.is_empty() or battle._ending_phase!="summary":return {}
	var admission := departure()
	if admission.is_empty() or admission!=battle.departure or battle.scene_id!=admission.prepared.adventure_id:return {}
	if battle.scene_id==31:
		if chapter_choice not in [0,1] or chapter309(battle).is_empty():return {}
	elif chapter_choice!=-1:return {}
	var trace := battle.battle_trace()
	if not _valid_departure_trace(trace,admission):return {}
	var facts := battle.result_inputs()
	if admission.get("record_result_times",false):
		if battle.result_growth_time<0:battle.result_growth_time=int(Time.get_unix_time_from_system())
		facts.clock_seed=battle.result_loot_time
		facts.growth_seed=battle.result_growth_time
		if not _valid_times([facts.clock_seed,facts.growth_seed]):return {}
	return Return.settle(state,admission,facts,battle.native_score,chapter_choice)


func finish(battle: Sortie, directory := SAVE_DIR, chapter_choice := -1) -> bool:
	var next := settled_result(battle,chapter_choice)
	if next.is_empty():return false
	var admission := departure()
	var trace := battle.battle_trace()
	var entry := {"scene":battle.scene_id,"trace":trace,"state_sha256":_state_hash(next)}
	if battle.scene_id==31:entry["choice"]=chapter_choice
	if admission.get("record_result_times",false):entry["result_times"]=[battle.result_loot_time,battle.result_growth_time]
	var completed := rounds.duplicate()
	completed.append(entry)
	var body := {"version":save_version,"source_path":origin_path,"source_sha256":state.origin_sha,"rounds":completed}
	var payload := JSON.stringify(body,"",true)
	var hash := payload.sha256_text()
	var root_path := ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(root_path)!=OK:return false
	var month := "january" if next.school.month==13 else "december" if next.school.month==12 else "april"
	var path := root_path.path_join("%s-%d-%s.%s" % [month,next.school.week,hash,EXTENSION])
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path)!=payload:return false
	else:
		var temporary := path+".%d-%d.tmp" % [OS.get_process_id(),Time.get_ticks_usec()]
		var output := FileAccess.open(temporary,FileAccess.WRITE)
		if output==null:return false
		output.store_string(payload)
		output.flush()
		var ok := output.get_error()==OK
		output.close()
		if not ok or DirAccess.rename_absolute(temporary,path)!=OK:
			if FileAccess.file_exists(temporary):DirAccess.remove_absolute(temporary)
			if not FileAccess.file_exists(path) or FileAccess.get_file_as_string(path)!=payload:return false
	state=next
	rounds=completed
	save_path=path
	return true


func load_progress(path: String) -> bool:
	var input := FileAccess.open(path,FileAccess.READ)
	if input==null or input.get_length()>4194304:return false
	var payload := input.get_as_text()
	var body=JSON.parse_string(payload)
	if not body is Dictionary or body.size()!=4 or not _integer(body.get("version"),1,CURRENT_VERSION) or not body.get("source_path") is String or not body.get("rounds") is Array:return false
	if body.rounds.is_empty() or body.rounds.size()>3:return false
	var candidate = get_script().new()
	if not candidate.load_origin(body.source_path) or body.get("source_sha256")!=candidate.state.origin_sha:return false
	candidate.save_version=int(body.version)
	for entry in body.rounds:
		var admission: Dictionary=candidate.departure()
		if admission.is_empty() or not entry is Dictionary or entry.size()!=(4 if admission.get("record_result_times",false) or admission.prepared.adventure_id==31 else 3) or entry.get("scene")!=admission.prepared.adventure_id or not _valid_departure_trace(entry.get("trace"),admission):return false
		if admission.get("record_result_times",false) and not _valid_times(entry.get("result_times")):return false
		var battle := Sortie.new()
		if not battle.open(admission):return false
		if admission.get("record_result_times",false):
			battle.result_loot_time=int(entry.result_times[0])
			battle.result_growth_time=int(entry.result_times[1])
		var trace: Dictionary=Sortie.Limits._source_numbers(entry.trace)
		if not Record.run_trace(battle,trace).supported or battle.battle_trace()!=trace or battle._ending_phase!="summary":return false
		var choice := -1
		if battle.scene_id==31:
			if not _integer(entry.get("choice"),0,1) or candidate.chapter309(battle).is_empty():return false
			choice=int(entry.choice)
		var next := Return.settle(candidate.state,admission,battle.result_inputs(),battle.native_score,choice)
		if next.is_empty() or _state_hash(next)!=entry.get("state_sha256"):return false
		candidate.state=next
		candidate.rounds.append(Sortie.Limits._source_numbers(entry))
		battle.close()
	save_version=candidate.save_version
	weapon_subtypes=candidate.weapon_subtypes
	result_slots=candidate.result_slots
	origin_path=candidate.origin_path
	state=candidate.state
	rounds=candidate.rounds
	save_path=path
	return true


static func _valid_times(value: Variant) -> bool:
	return value is Array and value.size()==2 and _integer(value[0],0,0x7fffffff) and _integer(value[1],0,0x7fffffff)


static func _state_hash(value: Dictionary) -> String:
	return JSON.stringify(value,"",true).sha256_text()


static func _valid_departure_trace(value:Variant,h:Dictionary) -> bool:
	var shared:bool=h.get("native_student_strategy",false)
	var equipped:bool=h.get("native_equipped_skills",false)
	var second_clock:bool=h.get("native_movement_version",0)>=43 or h.get("map02_exchange",false)
	if not _valid_trace(value,second_clock,h.get("map01_patrol",false),h.get("map01_student_ai",false) or shared,shared,equipped):return false
	if shared:
		var team:Array=h.prepared.rounds[0].student_ids
		for row in value.commands:
			if row[1]==18 and int(row[2]) not in team:return false
			if equipped and Sortie.TRACE_SKILLS.has(int(row[1])):
				var skill:int=Sortie.TRACE_SKILLS[int(row[1])]
				var owner:=int(row[2])
				if owner not in team or not h.participants.any(func(member):return member.character_id==owner and skill in member.equipped_skills):return false
				if not Sortie.skill_targets_unit(skill):
					var dimensions:Vector2i=Sortie.Map44Move.Regions.GRAPHS[h.prepared.adventure_id][0]
					if not Rect2i(Vector2i.ZERO,dimensions).has_point(Vector2i(int(row[3]),int(row[4]))):return false
	return true

static func _valid_trace(value: Variant, second_clock:=false, first_mission:=false, student_ai:=false, shared_strategy:=false, equipped_skills:=false) -> bool:
	if not value is Dictionary or value.size()!=4 or value.get("version")!=1 or value.get("overflow")!=false:return false
	if not value.get("commands") is Array or value.commands.size()>Record.MAX_COMMANDS:return false
	if not _integer(value.get("ticks"),0,Record.MAX_SORTIE_TICKS):return false
	var previous := 0
	for row in value.commands:
		if not row is Array or row.size()<2 or not _integer(row[0],previous,int(value.ticks)):return false
		previous=int(row[0])
		if shared_strategy and _integer(row[1],16,16):
			if row.size()!=3 or not _integer(row[2],0,3) or row[2] not in [0,3]:return false
			continue
		if student_ai and _integer(row[1],18,18):
			if row.size()!=4 or not _integer(row[2],1,33) or not _integer(row[3],0,3):return false
			continue
		if (first_mission or equipped_skills) and _integer(row[1],17,17):
			if row.size()!=5 or not _integer(row[2],1,33) or not _integer(row[3],0,95 if equipped_skills else 63) or not _integer(row[4],0,143 if equipped_skills else 95):return false
			continue
		if not _integer(row[1],1,11):return false
		var sizes := [0,3,2,5,4,3,2,5,5,5,4,4]
		if row.size()!=sizes[int(row[1])]:
			if not (second_clock and row[1]==3 and row.size()==6 and _integer(row[5],1,1)):return false
		for i in range(2,row.size()):
			if not _integer(row[i],0,1249):return false
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value==int(value) and value>=low and value<=high
