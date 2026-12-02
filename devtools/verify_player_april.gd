extends SceneTree
## Run "new", "resume" and "resume-first" in separate processes sharing one profile.
## All game actions enter through the viewport. Only the battlefield wait is accelerated.
const Saves := preload("res://sim/player_save_list.gd")
var entry
var proof := ""
var mode := ""
var audit := {}
var stopped := false
var visual := false

func _initialize() -> void:
	call_deferred("_run")

func require(ok: bool, label: String) -> bool:
	if not ok and not stopped:
		stopped = true
		printerr("FAIL ",label," screen=",entry.screen if entry else "")
		quit(1)
	return ok

func click(x: int,y: int,button := MOUSE_BUTTON_LEFT) -> void:
	var point := Vector2(x,y)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion,true)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = button
		event.pressed = pressed
		root.push_input(event,true)

func key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event,true)

func screen(wanted: String) -> bool:
	var deadline := Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		if entry.screen==wanted and (wanted!="title" or entry.current.allows_idle()): return true
		await process_frame
	return require(false,"expected "+wanted)

func frame(label: String) -> void:
	if not visual: return
	await create_timer(0.32).timeout
	await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	require(pixels.get_size()==Vector2i(1024,768) and pixels.save_png(proof.path_join(label+".png"))==OK,label)

func story(until: String) -> bool:
	for i in 360:
		if entry.screen==until: return true
		if not require(entry.screen=="story","chapter "+until): return false
		if not entry.current.chapter_card:
			var id: String = entry.cycle.player.chapter
			if not audit.pages.has(id):
				audit.pages[id] = 0
				if id in ["003","006","007","008","009"]: await frame("chapter-"+id)
			audit.pages[id] += 1
		key(KEY_SPACE)
		if i%8==0: await process_frame
	return require(false,"chapter did not finish")

func school_state() -> Dictionary:
	var data: PackedByteArray = entry.school_raw
	var base := 0x7a50e8
	return {"date":entry.school_fields.date,"students":entry.school_fields.students,"teachers":entry.school_fields.teachers,
		"group":entry.school_fields.groups[0],"mission":data.decode_s16(0x7aab16-base),"grade1":int(data[0x7a54cb-base]),
		"open":[int(data[0x7a55fd-base]),int(data[0x7a55fe-base])],"music":data.decode_s16(0x7a55f6-base),
		"score":data.decode_s32(0x7a511c-base),"background":data.decode_s16(0x7a5292-base)}

func save_week(week: int) -> bool:
	var label := "week%d" % week
	audit[label] = school_state()
	var s: Dictionary = audit[label]
	if not require(s.date==[4,week] and s.students==[3,4,9] and s.teachers==[101] and s.group==[3,4,9,-1] and s.mission==week,"school roster and task"):return false
	if not require([s.grade1,s.open,s.music,s.score,s.background] == ([5,[1,0],11,0,6] if week==1 else [1,[1,1],9,16533,8]),"school campaign values"):return false
	await frame(label+"-school")
	click(132,17)
	if not await screen("save"):return false
	if not require(Saves.entries().size()==week-1,"only explicit saves are visible"):return false
	click(293,257)
	if not require(entry.screen=="save" and Saves.entries().size()==week,"SAVE stays open after write"):return false
	var saved := str(entry.source_path)
	if not require(Saves.native_bytes(saved)==entry.school_raw,"saved image agrees with live school"): return false
	audit[label].sha256 = FileAccess.get_sha256(saved)
	# Keep one copy in the proof bundle. The profile and guest stage are temporary.
	if not require(DirAccess.copy_absolute(saved,proof.path_join(label+".SAV"))==OK,"preserve test save"):return false
	await frame(label+"-saved")
	click(731,258)
	return await screen("school")

func new_game() -> bool:
	if not require(Saves.entries().is_empty(),"new empty profile"):return false
	click(313,505)
	if not await screen("story"):return false
	await frame("new-card")
	if not await story("workroom"):return false
	await frame("first-office")
	click(917,741)
	if not await story("school"):return false
	if not await save_week(1):return false
	click(374,57)
	if not require(entry.current.confirming,"departure awaits confirmation"):return false
	await frame("confirm-sortie")
	click(456,404)
	if not await screen("sortie"):return false
	var battle = entry.current
	for i in 100:
		if battle.stage!="opening":break
		click(513,337)
	if not require(battle.stage=="notice","MAP01 briefing"):return false
	await frame("objective")
	click(512,336)
	if not require(battle.stage=="active","MAP01 started"):return false
	for cmd in [[56,837,668,496,319],[114,923,668,520,319],[172,880,653,520,323]]:
		click(26,cmd[0])
		click(cmd[1],cmd[2])
		click(cmd[3],cmd[4],MOUSE_BUTTON_RIGHT)
	# The native orders frame is recorded near the 45th tactical second.
	while battle.stage in ["active","event"] and (battle.session.elapsed<45*60 or battle.stage=="event"):
		if battle.stage=="event": click(512,336)
		else: battle._process(0.25)
	await frame("orders")
	for i in 20000:
		match battle.stage:
			"active","consuming": battle._process(1.0)
			"event","ending": click(512,336)
			"verdict": break
			_:return require(false,"unexpected battle state "+str(battle.stage))
		if i%20==0: await process_frame
	if not require(battle.stage=="verdict","battle verdict"):return false
	await frame("verdict")
	audit.orders = battle.session.battle_trace().commands.filter(func(row): return row[1]==3).map(func(row): return row.slice(2,5))
	if not require(audit.orders==[[3,15,38],[4,47,38],[9,31,27]],"original field orders"):return false
	audit.battle_clock = battle.session.elapsed
	audit.facts = battle.session.result_inputs()
	audit.score = battle.session.native_score
	if not require(audit.facts.result_selector==1 and audit.score.total_delta==16533 and audit.facts.units.all(func(row): return row.count_field_aa==0 and row.status_field_ae==0),"perfect defence"):return false
	click(510,336)
	if not require(battle.stage=="results","Results after confirmation"):return false
	await frame("results")
	click(520,727)
	if not await screen("growth"):return false
	audit.award = entry.current.after.last_result
	audit.facts.growth_seed = battle.session.result_growth_time if is_instance_valid(battle) else audit.facts.growth_seed
	while entry.current.page<0: await process_frame
	await frame("growth")
	for i in 60:
		if entry.current.page>=entry.current.pages.size():break
		key(KEY_SPACE)
	click(570,746)
	if not require(entry.current.page==0,"review the award dialogue"):return false
	for i in entry.current.pages.size():key(KEY_SPACE)
	click(871,746)
	if not await screen("story"):return false
	if not await story("workroom"):return false
	await frame("returned-office")
	click(917,741)
	if not await story("school"):return false
	if not require(audit.pages=={"003":153,"004":16,"005":9,"006":141,"007":43,"008":73,"009":13},"all seven scripts reached and exhausted"):return false
	return await save_week(2)

func resume(week: int) -> bool:
	click(313,539)
	if not await screen("load"): return false
	var entries: Array = entry.current._entries
	if not require(entries.size()==2,"exactly two confirmed slots at restart"):return false
	var row := entries.find_custom(func(item): return item.date=="1年04月%d週" % week)
	if not require(row>=0,"returned slot on title"):return false
	click(283,196+row*14)
	click(400,640)
	if not await screen("school"):return false
	audit.resumed = school_state()
	var previous: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(proof.path_join("new.json")))
	if not require(previous.pid!=OS.get_process_id() and FileAccess.get_sha256(entry.source_path)==previous["week%d" % week].sha256,"new process loaded the exact save"):return false
	if not require(entry.school_raw==FileAccess.get_file_as_bytes(proof.path_join("week%d.SAV" % week)) and entry.campaign.departure().prepared.adventure_id==week,"full returned state and next mission"):return false
	click(374,57)
	if not require(entry.current.confirming,"next week schedule responds"):return false
	await frame("restart-next" if week==2 else "restart-first")
	click(569,404)
	if not require(not entry.current.confirming and entry.school_fields.date==[4,week],"cancel preserves progress"):return false
	audit.next_mission = week
	return true

func _run() -> void:
	proof=OS.get_environment("APRIL_PROOF").replace("\\","/").simplify_path()
	mode=OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size()==1 else ""
	var user_path := OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not proof.is_absolute_path() or not user_path.to_lower().begins_with(proof.to_lower().trim_suffix("/")+"/") or mode not in ["new","resume","resume-first"]:
		printerr("Set APRIL_PROOF and an isolated child APPDATA/XDG_DATA_HOME; pass new, resume, or resume-first.")
		quit(2)
		return
	visual = DisplayServer.get_name()!="headless"
	audit = {"pid":OS.get_process_id(),"renderer":DisplayServer.get_name(),"pages":{}}
	entry = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(entry)
	await process_frame
	click(502,378)
	if not await screen("title"):return
	if mode=="new":
		if not await new_game():return
	else:
		if not await resume(2 if mode=="resume" else 1):return
	click(970,17)
	if not await screen("title"):return
	click(313,572)
	for wait in 2500:
		if entry.current.confirming_exit: break
		await process_frame
	if not require(entry.current.confirming_exit,"title exit confirmation"): return
	var file := FileAccess.open(proof.path_join(mode+".json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(audit,"\t"))
	file.close()
	click(455,390)
	await create_timer(12.0).timeout
	require(false,"title failed to exit")
