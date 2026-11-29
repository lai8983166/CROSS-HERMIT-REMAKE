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
var save_version := 74
var weapon_subtypes := {}

func load_origin(path: String) -> bool:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()!=0x306d4:return false
	var raw:=file.get_buffer(0x306d4)
	var next := Return.from_save(raw)
	if next.is_empty():return false
	weapon_subtypes.clear()
	for id in next.school.student_ids:
		weapon_subtypes[id]=raw[0x7bc6ac-Return.Native.BASE+int(id)*0x4a0+0x72]
	origin_path=path
	save_version=74
	state=next
	rounds=[]
	save_path=""
	return true


func departure() -> Dictionary:
	var handoff := Return.handoff(state) if not state.is_empty() else {}
	if save_version>=2 and handoff.get("date")==[13,2]:handoff["native_movement_version"]=37 if save_version==38 else save_version
	if save_version>=38 and handoff.get("date")==[13,2]:handoff["record_result_times"]=true
	if save_version>=33 and handoff.get("date")==[13,2]:
		for member in handoff.participants:member.native_weapon_subtype=weapon_subtypes[member.character_id]
	return handoff


func finish(battle: Sortie, directory := SAVE_DIR) -> bool:
	if state.is_empty() or battle._ending_phase!="summary":return false
	var admission := departure()
	if admission.is_empty() or admission!=battle.departure or battle.scene_id!=admission.prepared.adventure_id:return false
	var trace := battle.battle_trace()
	if not _valid_trace(trace,admission.get("native_movement_version",0)>=43):return false
	var facts := battle.result_inputs()
	if admission.get("record_result_times",false):
		if battle.result_growth_time<0:battle.result_growth_time=int(Time.get_unix_time_from_system())
		facts.clock_seed=battle.result_loot_time
		facts.growth_seed=battle.result_growth_time
		if not _valid_times([facts.clock_seed,facts.growth_seed]):return false
	var next := Return.settle(state,admission,facts,battle.native_score)
	if next.is_empty():return false
	var entry := {"scene":battle.scene_id,"trace":trace,"state_sha256":_state_hash(next)}
	if admission.get("record_result_times",false):entry["result_times"]=[facts.clock_seed,facts.growth_seed]
	var completed := rounds.duplicate()
	completed.append(entry)
	var body := {"version":save_version,"source_path":origin_path,"source_sha256":state.origin_sha,"rounds":completed}
	var payload := JSON.stringify(body,"",true)
	var hash := payload.sha256_text()
	var root_path := ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(root_path)!=OK:return false
	var month := "january" if next.school.month==13 else "april"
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
	if not body is Dictionary or body.size()!=4 or not _integer(body.get("version"),1,74) or not body.get("source_path") is String or not body.get("rounds") is Array:return false
	if body.rounds.is_empty() or body.rounds.size()>3:return false
	var candidate = get_script().new()
	if not candidate.load_origin(body.source_path) or body.get("source_sha256")!=candidate.state.origin_sha:return false
	candidate.save_version=int(body.version)
	for entry in body.rounds:
		var admission: Dictionary=candidate.departure()
		if admission.is_empty() or not entry is Dictionary or entry.size()!=(4 if admission.get("record_result_times",false) else 3) or entry.get("scene")!=admission.prepared.adventure_id or not _valid_trace(entry.get("trace"),admission.get("native_movement_version",0)>=43):return false
		if admission.get("record_result_times",false) and not _valid_times(entry.get("result_times")):return false
		var battle := Sortie.new()
		if not battle.open(admission):return false
		if admission.get("record_result_times",false):
			battle.result_loot_time=int(entry.result_times[0])
			battle.result_growth_time=int(entry.result_times[1])
		var trace: Dictionary=Sortie.Limits._source_numbers(entry.trace)
		if not Record.run_trace(battle,trace).supported or battle.battle_trace()!=trace or battle._ending_phase!="summary":return false
		var next := Return.settle(candidate.state,admission,battle.result_inputs(),battle.native_score)
		if next.is_empty() or _state_hash(next)!=entry.get("state_sha256"):return false
		candidate.state=next
		candidate.rounds.append(Sortie.Limits._source_numbers(entry))
		battle.close()
	save_version=candidate.save_version
	weapon_subtypes=candidate.weapon_subtypes
	origin_path=candidate.origin_path
	state=candidate.state
	rounds=candidate.rounds
	save_path=path
	return true


static func _valid_times(value: Variant) -> bool:
	return value is Array and value.size()==2 and _integer(value[0],0,0x7fffffff) and _integer(value[1],0,0x7fffffff)


static func _state_hash(value: Dictionary) -> String:
	return JSON.stringify(value,"",true).sha256_text()


static func _valid_trace(value: Variant, second_clock:=false) -> bool:
	if not value is Dictionary or value.size()!=4 or value.get("version")!=1 or value.get("overflow")!=false:return false
	if not value.get("commands") is Array or value.commands.size()>Record.MAX_COMMANDS:return false
	if not _integer(value.get("ticks"),0,Record.MAX_SORTIE_TICKS):return false
	var previous := 0
	for row in value.commands:
		if not row is Array or row.size()<2 or not _integer(row[0],previous,int(value.ticks)) or not _integer(row[1],1,11):return false
		previous=int(row[0])
		var sizes := [0,3,2,5,4,3,2,5,5,5,4,4]
		if row.size()!=sizes[int(row[1])]:
			if not (second_clock and row[1]==3 and row.size()==6 and _integer(row[5],1,1)):return false
		for i in range(2,row.size()):
			if not _integer(row[i],0,1249):return false
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value==int(value) and value>=low and value<=high
