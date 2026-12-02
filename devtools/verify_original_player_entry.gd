extends SceneTree
## Run only with an empty isolated Godot user directory. Inputs are local to this viewport.
const SaveList := preload("res://sim/player_save_list.gd")
const Legacy := preload("res://sim/school_playground.gd")
var entry
var captures := ""
var failures := PackedStringArray()
var assertions := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, detail: String) -> bool:
	assertions += 1
	if not ok:
		failures.append(detail)
		printerr("FAIL ", detail)
	return ok


func mouse(point: Vector2, click := true) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion,true)
	if click:
		for down in [true,false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.pressed = down
			root.push_input(event,true)


func until_screen(wanted: String, seconds := 12.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000)
	while entry.screen != wanted and Time.get_ticks_msec() < limit:
		await process_frame
	return check(entry.screen == wanted,"expected " + wanted + ", got " + entry.screen)


func title_ready() -> bool:
	if not await until_screen("title"): return false
	var limit := Time.get_ticks_msec()+15000
	while not entry.current.allows_idle() and Time.get_ticks_msec()<limit:
		await process_frame
	return check(entry.current.allows_idle(),"title accepts input after transition")


func snap(file: String) -> void:
	if captures.is_empty(): return
	await RenderingServer.frame_post_draw
	var output := root.get_texture().get_image()
	check(output != null and output.save_png(captures.path_join(file+".png")) == OK,"render " + file)


func _finish() -> void:
	print("player entry: %d checks, %d failures" % [assertions,failures.size()])
	if is_instance_valid(entry):
		root.remove_child(entry)
		entry.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var profile := OS.get_environment("CROSS_HERMIT_TEST_PROFILE").replace("\\","/").simplify_path()
	if args.size() < 1 or not profile.is_absolute_path() or not OS.get_user_data_dir().replace("\\","/").begins_with(profile.trim_suffix("/")+"/") or not SaveList.entries().is_empty():
		printerr("Set CROSS_HERMIT_TEST_PROFILE and APPDATA/XDG_DATA_HOME to an isolated empty directory and pass the fixture directory.")
		quit(2)
		return
	if args.size()>1:
		captures=args[1]
		DirAccess.make_dir_recursive_absolute(captures)
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	check(scene=="res://game_entry.tscn","default player scene")
	entry = load(scene).instantiate()
	root.add_child(entry)
	check(entry.screen=="opening" and entry.current.kind=="opening","cold boot plays original film")
	await process_frame
	mouse(Vector2(502,378))
	if not await title_ready(): await _finish(); return
	mouse(Vector2(502,378),false)
	await snap("title")
	# Use the real timer callback at its boundary, without waiting through another minute/film.
	entry._process(entry.TITLE_WAIT-1.0)
	check(entry.screen=="title","title stays before deadline")
	entry._process(1.1)
	if not await until_screen("opening"): await _finish(); return
	entry.current._process((entry.current.frame_count+61)/60.0)
	if not await title_ready(): await _finish(); return
	mouse(Vector2(313,539))
	if not await until_screen("load"): await _finish(); return
	check(entry.current._entries.is_empty(),"empty LOAD list")
	mouse(Vector2(313,539),false)
	await snap("empty")
	mouse(Vector2(397,640))
	check(entry.screen=="load" and entry.click_sound.stream!=null,"disabled LOAD sound, keeps list open")
	mouse(Vector2(638,639))
	if not await title_ready(): await _finish(); return
	mouse(Vector2(638,639),false)
	await snap("cancel")
	if not captures.is_empty():
		for action in ["option","multi"]:
			mouse(Vector2(473,539 if action=="option" else 507))
			if not await until_screen(action): await _finish(); return
			mouse(Vector2(473,539 if action=="option" else 507),false)
			await snap(action)
			if action=="multi":
				mouse(Vector2(453,412))
				await snap("multi-next")
			mouse(Vector2(510,444 if action=="option" else 429))
			if not await title_ready(): await _finish(); return
	mouse(Vector2(313,505))
	if not await until_screen("story"): await _finish(); return
	var fields: Dictionary = entry.cycle.player.state
	check(fields.date==[4,1] and fields.teachers==[101] and fields.students==[3,4,9],"new game roster/calendar")
	check(entry.cycle.raw.decode_s32(0x7a511c-entry.cycle.BASE)==0 and entry.cycle.source_sha==entry.cycle.ORIGIN_SHA,"new game origin and score")
	check(entry.current.chapter_card and entry.cycle.player.chapter=="003","April chapter card")
	mouse(Vector2(313,505),false)
	await snap("chapter")
	entry.current._process(entry.current.remaining+0.1)
	check(entry.cycle.player.text.begins_with("就在這被稱為愛爾梅納斯的大地一角，") and not entry.current.chapter_card,"original first page")
	check(entry.current.page_text==entry.cycle.player.text,"visible text belongs to active player")
	await snap("first")
	var first: String = entry.current.page_text
	mouse(Vector2(702,487))
	check(entry.current.page_text!=first,"second legal page")
	# Simulate a fresh process entering its configured main scene for LOAD.
	root.remove_child(entry)
	entry.free()
	var folder := ProjectSettings.globalize_path("user://saves")
	DirAccess.make_dir_recursive_absolute(folder)
	for name_of_save in ["prebattle.sav","returned.sav"]:
		check(DirAccess.copy_absolute(args[0].path_join(name_of_save),folder.path_join(name_of_save))==OK,"stage "+name_of_save)
	var legacy := Legacy.new()
	check(legacy.start().supported and legacy.save_week_state().supported,"build earlier remake progress")
	var original_hash := FileAccess.get_sha256(folder.path_join("returned.sav"))
	entry = load(scene).instantiate()
	root.add_child(entry)
	await process_frame
	mouse(Vector2(502,378))
	if not await title_ready(): await _finish(); return
	mouse(Vector2(313,539))
	if not await until_screen("load"): await _finish(); return
	var rows: Array = entry.current._entries
	check(rows.size()==3,"two original saves plus legacy")
	var row := rows.find_custom(func(item): return item.name=="returned")
	if not check(row>=0,"find return save"): await _finish(); return
	check(rows[row].date=="1年04月2週","original date column")
	mouse(Vector2(283,196+row*14))
	await snap("occupied")
	mouse(Vector2(400,640))
	if not await until_screen("school"): await _finish(); return
	check(entry.school_fields.date==[4,2] and entry.school_fields.students==[3,4,9] and entry.current.score==16533,"saved date, roster and score restored")
	mouse(Vector2(252,108))
	check(entry.current.selected==3 and entry.source_path.get_file()=="returned.sav","school responds to loaded student")
	check(FileAccess.get_sha256(entry.source_path)==original_hash,"original save preserved")
	mouse(Vector2(38,15))
	if not await until_screen("load"): await _finish(); return
	mouse(Vector2(638,639))
	check(entry.screen=="school" and entry.school_fields.date==[4,2],"school LOAD cancel preserves the week")
	mouse(Vector2(970,17))
	if not await title_ready(): await _finish(); return
	mouse(Vector2(313,539))
	if not await until_screen("load"): await _finish(); return
	rows = entry.current._entries
	row=rows.find_custom(func(item): return item.path==Legacy.SAVE_PATH)
	mouse(Vector2(283,196+row*14))
	mouse(Vector2(400,640))
	if not await until_screen("legacy"): await _finish(); return
	check(entry.current.model.state()==legacy.state() and entry.current.save_path==Legacy.SAVE_PATH,"old remake resumed")
	check(not entry.current.get_node("ChapterLibrary").visible and not entry.current.battle_button.is_visible_in_tree(),"developer launchers hidden")
	# Backup-only old profiles must remain selectable using their logical primary filename.
	var legacy_sha := FileAccess.get_sha256(Legacy.SAVE_PATH)
	check(DirAccess.rename_absolute(Legacy.SAVE_PATH,Legacy.SAVE_PATH+".bak")==OK,"stage backup-only profile")
	var recovered := Legacy.new()
	check(SaveList.entries().any(func(item): return item.path==Legacy.SAVE_PATH) and recovered.load_week_state().get("status")=="recovered_backup" and recovered.state()==legacy.state(),"recover older profile backup")
	check(FileAccess.get_sha256(Legacy.SAVE_PATH+".bak")==legacy_sha,"backup preserved")
	var historical := OS.get_environment("CROSS_HERMIT_TEST_CHSCHOOL")
	if not historical.is_empty():
		entry._open_load(false)
		entry._load_slot(historical)
		check(entry.screen=="school" and entry.campaign.rounds.size()>0 and entry.school_fields.date==[entry.campaign.state.school.month,entry.campaign.state.school.week],"content-verified continuation restores its returned week")
	await _finish()
