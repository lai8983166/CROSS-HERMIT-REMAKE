extends RefCounted
## Reconstruct a local battle from player commands, not saved result fields.
const Combat := preload("res://sim/school_combat_session.gd")
const Roles := preload("res://sim/all_result_role_replay.gd")
const NOVEMBER_STUDENTS := [1,3,4,5,6,8,9,11,13,14,15,16,17,18,32]
const MAX_TICKS := 54064
const MAX_COMMANDS := 4096
const MAX_SORTIE_TICKS := 216000
static var _cache: Dictionary = {}


static func replay(preparation: Dictionary, combat: Dictionary, trace: Variant) -> Dictionary:
	if not valid_trace(trace): return _failure("invalid_battle_trace")
	var session := Combat.new()
	if not session.open(preparation,combat): return _failure("battle_context_rejected")
	# Even a warm cache must pass the current source/context admission in open().
	# These additional rules are read later, during result confirmation.
	var key := _cache_key(preparation,combat,trace)
	if _cache.has(key): return _cache[key].duplicate(true)
	var run := run_trace(session,trace)
	if not run["supported"]: return run
	var ending := session.ending_snapshot()
	if ending["phase"]!="summary" or ending["settlement"].get("phase")!="round_result":
		return _failure("battle_result_not_reached")
	session.confirm_result(); session.confirm_result()
	var receipt := session.take_handoff()
	if receipt.get("successor")!="adv_ch003_pending" or receipt["battle_trace"]!=trace:
		return _failure("battle_record_mismatch")
	var result := {"supported":true,"receipt":receipt}
	# Cache only successful executions, keyed by full source context and commands.
	# It avoids replaying the same battle for each story-page backup validation.
	if _cache.size()>=4: _cache.erase(_cache.keys()[0])
	_cache[key] = result.duplicate(true)
	return result


static func run_trace(session: Combat, trace: Dictionary, observe: Callable = Callable()) -> Dictionary:
	for row in trace["commands"]:
		if not _advance(session,row[0]):
			if observe.is_valid():observe.call(row,false)
			return _failure("battle_trace_timing_rejected")
		var accepted := false
		match row[1]:
			1: accepted = session.advance_opening(row[2]==1)
			2: accepted = session.advance_event()
			3:
				var cell:=Vector2i(row[3],row[4])
				accepted=session.call("move_on_second_clock",row[2],cell) if row.size()==6 else session.command_move(row[2],cell)
			4: accepted = session.command_attack(row[2],row[3])
			5: accepted = session.stop(row[2])
			16: accepted = session.set_party_standby(row[2]==3)
			17: accepted = session.call("cast_field_spell",row[2],Vector2i(row[3],row[4]),29)
			18: accepted = session.call("command_student_ai",row[2],row[3])
			6: accepted = session.request_return()
			10,11,12,15: accepted = session.call("cast_aimed_skill",row[2],row[3],2 if row[1]==15 else 75 if row[1]==12 else 11 if row[1]==10 else 20)
			9,13,14: accepted = session.call("cast_field_spell",row[2],Vector2i(row[3],row[4]),48 if row[1]==14 else 55 if row[1]==13 else 31)
			7,8: accepted = session.call("cast_field_spell",row[2],Vector2i(row[3],row[4]),59 if row[1]==7 else 57)
		if observe.is_valid():observe.call(row,accepted)
		if not accepted: return _failure("battle_trace_command_rejected")
	if not _advance(session,trace["ticks"]): return _failure("battle_trace_terminal_rejected")
	for i in range(4): session.advance_exit()
	return {"supported":true}


static func _cache_key(preparation: Dictionary, combat: Dictionary, trace: Dictionary) -> String:
	var sources := []
	for path in ["res://data/school_course_confirmation_rules.json",Combat.Settlement.Preparation.RULE_PATH]:
		sources.append(FileAccess.get_sha256(path))
	return JSON.stringify([preparation,combat,trace,sources],"",true).sha256_text()


static func _advance(session: Combat, target: int) -> bool:
	while session._trace_clock < target:
		if session._ending_phase!="active": return false
		session.tick()
	return session._trace_clock==target


static func valid_trace(trace: Variant, sortie := false, seven := false, may_five := false, june_one := false, june_two := false, june_three := false, june_four := false, june_five := false, july_eighteen := false, july_nine := false, july_fourteen := false, july_five := false, august_twenty := false, august_twenty_one := false, august_thirty_five := false, september_twenty_two := false, september_twenty_four := false, november_forty_one := false, december_thirty_one := false) -> bool:
	if not _valid_trace_header(trace,MAX_SORTIE_TICKS if sortie else MAX_TICKS):return false
	var full_roster := august_thirty_five or september_twenty_two or september_twenty_four or november_forty_one or december_thirty_one
	var august := august_twenty or august_twenty_one or full_roster
	var july_battle := july_eighteen or july_nine or july_fourteen or august
	var wide_june := june_three or june_four
	var previous := 0
	for row in trace["commands"]:
		if not _valid_command_row(row,previous,trace.ticks,11 if full_roster else 9 if august_twenty_one else 8 if july_battle or june_one or june_two or wide_june else 6,sortie):return false
		previous=row[0]
		if row[1]==16:continue
		if december_thirty_one:
			if not _valid_december_command(row):return false
			continue
		if november_forty_one:
			if row[1] in [7,8,9]:
				if row[2] not in NOVEMBER_STUDENTS or not Rect2i(0,0,128,192).has_point(Vector2i(row[3],row[4])):return false
				continue
			if row[1] in [10,11]:
				if row[2] not in NOVEMBER_STUDENTS or not Roles._bounded(row[3],1000,1249):return false
				continue
			if row[1]==4 and row[2] in NOVEMBER_STUDENTS and row[3] in NOVEMBER_STUDENTS:continue
		if row[1] in [10,11] and (row[2]!=(5 if row[1]==10 else 4) or not Roles._bounded(row[3],1000,1249)):return false
		if row[1]==1 and (september_twenty_two or september_twenty_four or november_forty_one) and row[2]!=1:return false
		if row[1]==1 and (august_twenty_one or august_thirty_five or row[2] not in [0,1]): return false
		if sortie and not (seven or wide_june or july_nine or september_twenty_four) and row[1]==2: return false
		if row[1] in [3,4,5,18] and row[2] not in ([1,3,4,5,6,8,9,11,13,14,15,16,17,18,32] if november_forty_one else [1,2,3,4,5,6,8,9,13,16,17] if full_roster else [1,2,3,4,5,6,8,9,16,17] if july_five or august else [1,2,3,4,5,6,8,9] if july_battle or june_two or wide_june or june_five else [1,3,4,5,6,8,9] if june_one else [3,4,5,8,9,1247,1248] if seven else [3,4,5,6,8,9] if may_five else [3,4,5,9] if sortie else [3,4,9,1249]): return false
		if row[1] in [7,8,9] and (row[2]!=(9 if row[1]==9 else 3) or not Roles._bounded(row[3],0,127 if july_fourteen or august_twenty_one or november_forty_one else 95 if wide_june or september_twenty_four else 63) or not Roles._bounded(row[4],0,191 if july_fourteen or august_twenty_one or november_forty_one else 143 if wide_june or september_twenty_four else 95)):return false
		if row[1]==3 and (row[3]<0 or row[3]>(127 if july_fourteen or august_twenty_one or november_forty_one else 95 if september_twenty_four or (sortie and not july_battle) else 63) or row[4]<0 or row[4]>(191 if july_fourteen or august_twenty_one or november_forty_one else 143 if september_twenty_four or (sortie and not july_battle) else 95)): return false
		if row[1]==4 and not Roles._bounded(row[3],1000,1249):
			if not (july_battle or june_one or june_two or wide_june) or row[2] not in ([8,9] if july_battle else [8]) or row[3] not in ([1,3,4,5,6,8,9,11,13,14,15,16,17,18,32] if november_forty_one else [1,2,3,4,5,6,8,9,13,16,17] if full_roster else [1,2,3,4,5,6,8,9,16,17] if august else [1,2,3,4,5,6,8,9] if july_battle or june_two or wide_june else [1,3,4,5,6,8,9]):return false
	return true


static func _valid_trace_header(trace: Variant, tick_limit: int) -> bool:
	return trace is Dictionary and trace.size()==4 and trace.get("version")==1 and trace.get("overflow")==false and Roles._bounded(trace.get("ticks"),0,tick_limit) and trace.get("commands") is Array and trace.commands.size()<=MAX_COMMANDS


static func _valid_command_row(row: Variant, previous: int, ticks: int, maximum_op: int, student_strategy:=false) -> bool:
	if not row is Array or row.size()<2 or not Roles._bounded(row[0],previous,ticks) or not row[1] is int:return false
	if row[1]==18:return student_strategy and row.size()==4 and Roles._bounded(row[2],1,33) and Roles._bounded(row[3],0,3)
	if row[1]==16:return row.size()==3 and row[2] is int and row[2] in [0,3]
	if not Roles._bounded(row[1],1,maximum_op):return false
	return row.size()==[0,3,2,5,4,3,2,5,5,5,4,4,4,5,5,4][row[1]] and row.all(func(value):return value is int)


static func valid_winter_trace(trace: Variant, bounds: Vector2i, actor_count: int, january:=false) -> bool:
	if not _valid_trace_header(trace,MAX_SORTIE_TICKS):return false
	var previous:=0
	for row in trace.commands:
		if not _valid_command_row(row,previous,trace.ticks,15 if january else 11,true) or not _valid_winter_command(row,bounds,actor_count):return false
		previous=row[0]
	return true


static func _valid_winter_command(row: Array, bounds: Vector2i, actor_count: int) -> bool:
	match row[1]:
		16,18:return true # _valid_command_row checked the preference.
		1:return row[2]==1
		3,7,8,9,13,14:
			var actor_ok:bool=Roles._bounded(row[2],1,33)
			return actor_ok and Rect2i(Vector2i.ZERO,bounds).has_point(Vector2i(row[3],row[4]))
		4:return Roles._bounded(row[2],1,33) and (Roles._bounded(row[3],1250-actor_count,1249) or Roles._bounded(row[3],1,33))
		5:return Roles._bounded(row[2],1,33)
		6:return true
		10,11,12,15:return Roles._bounded(row[2],1,33) and Roles._bounded(row[3],1250-actor_count,1249)
	return false


static func _valid_december_command(row: Array) -> bool:
	const STUDENTS := [1,2,3,5,6,7,8,9,11,13,14,15,16,17,18,28,32]
	const ESCORTS := [1237,1236,1235]
	match row[1]:
		18:return row[2] in STUDENTS
		1:return row[2]==1
		3:return (row[2] in STUDENTS or row[2] in ESCORTS) and Roles._bounded(row[3],0,95) and Roles._bounded(row[4],0,95)
		4:return row[2] in STUDENTS and (Roles._bounded(row[3],1166,1249) or row[3] in STUDENTS)
		5:return row[2] in STUDENTS or row[2] in ESCORTS
		6:return true
		7,8,9:return row[2] in STUDENTS and Roles._bounded(row[3],0,95) and Roles._bounded(row[4],0,95)
		10,11:return row[2] in STUDENTS and Roles._bounded(row[3],1166,1249)
	return false


static func _failure(reason: String) -> Dictionary:
	return {"supported":false,"reason":reason}
