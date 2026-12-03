extends SceneTree
## Ordinary-school departure, live abilities, result submission and versioned replay.
const Model := preload("res://sim/school_playground.gd")
const Ledger := preload("res://sim/school_sortie_record.gd")
const Native := preload("res://sim/school_native_campaign.gd")
const School = preload("res://school_playground.tscn")


func _initialize() -> void:
	call_deferred("run")


func read_json(path: String) -> Variant:
	return Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(path)))


func prepare(model: Model, path: String) -> bool:
	match FileAccess.get_sha256(path):
		"1f568e05f6615d7f83a826cc90bf44e8b4f00f39cb9056df690e8eedaa9c164c":
			print("Replaying archived v40 school week")
			if not model.load_week_state(path).supported or model.stage()!="returned_school":return false
			print("Archived week restored with ",model.export_save().commands.size()," original commands")
		"6c3187809412a85496b7a74f16da0238480554f8bae45f59c949d722ac6fd4fa":
			# Equivalent short entry from the sealed school lesson before preparing this week.
			var flow := Model.Postbattle.new()
			flow.bundle = read_json(path).before
			flow.phase = "returned_school"
			var history := flow.Adventures.initial()
			var rules := flow.Adventures.rules()
			for week in 44:
				history = flow.Adventures.advance(history,flow.Adventures._mandatory_id(5+week/5,week%5+1))
				flow.Adventures._open(history,5+(week+1)/5,(week+1)%5+1,rules)
			flow.planning = {"ledger":history}
			model._postbattle = flow
		_:return false
	return true


# Rebuild a short, complete school-week prefix from actual historical input.
# Its first battle has the same outcome under both rules.
func check_week_roundtrip(path: String) -> bool:
	if FileAccess.get_sha256(path)!="1f568e05f6615d7f83a826cc90bf44e8b4f00f39cb9056df690e8eedaa9c164c":return false
	var model:=Model.new()
	if not model.start().supported:return false
	for command in read_json(path).commands:
		if command.op!="sortie_finish":
			if not model.execute(command).supported:return false
			continue
		var before:=model.export_save()
		var copy:=Model.new()
		if not copy.restore(before).supported:return false
		if not model.execute(command).supported:return false
		var old_save:=model.export_save()
		var current: Dictionary={"op":"sortie_finish","trace":{"version":Ledger.SCHOOL_EFFECTS_VERSION,"battle":command.trace}}
		if not copy.execute(current).supported:return false
		var current_save:=copy.export_save()
		if model.state()!=copy.state() or old_save.commands.back()!=command or current_save.commands.back()!=current:return false
		for saved in [old_save,current_save]:
			var loaded:=Model.new()
			if not loaded.restore_text(JSON.stringify(saved)).supported or loaded.export_save()!=saved:return false
		print("School week format ",old_save.version," preserved; saved and restored old/new results with ",old_save.commands.size()," commands")
		return true
	return false


func check(args: PackedStringArray) -> bool:
	var school=School.instantiate()
	school.autosave=false
	root.add_child(school)
	if not prepare(school.model,args[0]):return false
	if FileAccess.get_sha256(args[1])!="a9f43d7f10ab622dbd0c9689b7f87929f2b8ec32b4d1e1ea80e31f3abb15ae12":return false
	var orders: Array=[{"op":"return_move","kind":"student","member_id":3,"target_group":4,"target_slot":3}]
	orders.append_array(read_json(args[1]))
	orders.append({"op":"return_select","adventure":37})
	for group in 5:orders.append({"op":"return_mode","group":group,"teaching":false})
	orders.append({"op":"return_depart"})
	for order in orders:
		if not school.model.execute(order).supported:printerr("rejected school command ",order);return false
	var admission: Dictionary=school.model.read_postbattle().planning.handoff
	if admission.has("arrow_impacts") or admission.has("native_sha256"):return false
	school._open_sortie()
	if school.sortie_trial == null:return false
	var battle=school.sortie_trial
	battle.set_process(false)
	var s= battle.session
	if not s.january_active or s.scene_id!=37 or not s.ward_impacts:return false
	for rule in ["arrow_impacts","storm_impacts","magic_ward_impacts"]:
		if not s.departure.get(rule,false):return false
	if school.model.read_postbattle().planning.handoff != admission:return false
	while s._ending_phase=="opening":s.advance_opening(true)
	if not s.cast_field_spell(30,s.find_unit(30).cell,55) or not s.command_move(5,Vector2i(42,8)):return false
	while s.elapsed<110 and not s.cast_aimed_skill(5,1248,11):s.tick()
	if not s.aimed_skills.has(5):return false
	var archer: Dictionary = s.aimed_skills[5]
	while s.elapsed<archer.release+30:s.tick()
	if s.sync_effects.arrow_targets.size()!=1 or not s.sync_effects.arrow_targets[0].get("applied",false):return false
	print("MAP37 school arrow release/target/damage ",archer.release,"/",s.sync_effects.arrow_targets[0].start,"/",s.sync_effects.arrow_targets[0].due)
	while s.elapsed<s.field_spell.release:s.tick()
	if s.pending_wards.size()<2:return false
	var arrivals: Array=s.pending_wards.map(func(w):return w.start)
	print("MAP37 school ward recipients ",arrivals.size()," onset ",arrivals.min(),"..",arrivals.max())
	if not s.cast_field_spell(13,s.find_unit(13).cell,57):return false
	var barrier: Dictionary = s.other_field_casts.get(13,s.field_spell)
	if not s.command_move(3,Vector2i(36,15)):return false
	var barrier_release: int=barrier.release
	while s.elapsed < barrier_release:s.tick()
	var shields: Array=s.pending_wards.filter(func(w):return w.skill==57)
	if shields.is_empty() or shields.any(func(w):return w.start<=barrier_release):return false
	print("MAP37 school barrier release ",barrier_release,", delayed recipients ",shields.size())
	while s.elapsed < 1200 and not s.cast_field_spell(3,s.find_unit(1248).cell,59):s.tick()
	var storm: Dictionary = s.other_field_casts.get(3,s.field_spell)
	if storm.get("skill")!=59:printerr("storm not in range ",s.find_unit(3).cell);return false
	var storm_seen := false
	while s.elapsed <= storm.release+180:
		for impact in s.sync_effects.storm_targets:
			if impact.id==1248 and impact.get("applied",false):
				print("MAP37 school storm caster release/target/damage ",storm.release,"/",impact.start,"/",impact.start+8)
				storm_seen = true
				break
		if storm_seen:break
		s.tick()
	if not storm_seen:return false
	# Repeat real movement commands toward the first-floor exit once the party is free to move.
	for step in 8000:
		if s._ending_phase!="active":break
		if step%24 == 0:
			for unit in s.controlled_units():
				if unit.get("summon_phase","")=="" and unit.limits.hp>0:
					s.command_move(unit.instance_id,Vector2i(17,73))
		s.tick()
	if s._ending_phase=="active":printerr("entrance party did not reach exit: ",s.elapsed);return false
	while s._ending_phase=="consuming":s.advance_exit()
	var facts: Dictionary=s.result_inputs()
	if facts.is_empty():printerr("floor result ",s._ending_phase);return false
	var trace:=Ledger.school_trace(s)
	var old: Dictionary=trace.battle
	for invalid in [{"version":5,"battle":trace},{"version":5,"battle":old,"extra":0},{"version":5,"battle":false},{"version":5,"battle":old.floors[0]}]:
		if Ledger.valid_trace(invalid,admission.date,37) or Ledger.replay(admission,invalid).supported:return false
	if not Ledger.valid_trace(old,admission.date,37) or not Ledger.valid_trace(trace,admission.date,37):return false
	Ledger._cache.clear()
	var replay:=Ledger.replay(admission,trace)
	if not replay.supported or replay.facts!=facts:printerr("current replay rejected ",replay);return false
	var next=s.next_floor()
	if next==null or next.departure!=s.departure:return false
	next.close()
	battle.result_confirmed.emit(s)
	if school.model.stage()!="sortie_result":printerr("school result rejected ",school.model.stage());return false
	var commands: Array=school.model.export_save().commands
	if commands.back().get("trace")!=trace:return false
	print("School result ",facts.result_selector,", trace ",trace.version,"/",old.version,", ",old.floors[0].ticks," ticks; session facts matched replay")
	var native:=Native.new()
	if not native.load_origin(args[2]):return false
	for version in [101,102,103]:
		native.save_version=version
		var source:=native.departure()
		if not source.has("native_sha256") or not Ledger.school_departure(source).is_empty():return false
		if source.get("arrow_impacts",false)!=(version>=102) or source.get("magic_ward_impacts",false)!=(version>=103):return false
		if Native._valid_departure_trace(trace,source):return false
	school.free()
	return true


func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [3,4]:quit(2);return
	var success:=check(args)
	if success and args.size()==4:success=check_week_roundtrip(args[3])
	if not success:printerr("ordinary school sortie rules failed")
	quit(0 if success else 1)
