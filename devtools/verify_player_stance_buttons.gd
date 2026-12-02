extends "verify_player_flow.gd"
## A fourth process, after new/resume/resume-first, in the same qualified guest profile.
## The first-week slot is loaded through the title. Each crop is top-down, packed RGB8.

const BUTTON_STRIP := Rect2i(462,649,154,36)
const BUTTON_CENTERS := [480,518,556,594]
const PARK := Vector2i(785,688)
var strips := PackedByteArray()


func record(row: Dictionary, before: Dictionary) -> void:
	sequence += 1
	row.merge({"n":sequence,"msec":Time.get_ticks_msec(),"before":before,"after":state()})
	audit.inputs.append(row)


func enter_first_sortie() -> bool:
	if not await opening_check(): return false
	click(313,539)
	if not await screen("load"): return false
	var slots: Array = entry.current._entries
	var index := slots.find_custom(func(item): return item.date == "1年04月1週")
	if not require(slots.size() == 2 and index >= 0,"both route saves are present at the title"): return false
	click(283,196+index*14)
	click(400,640)
	if not await screen("school"): return false
	var school: Dictionary = school_state()
	if not require(school.date == [4,1] and school.mission == 1 and school.students == [3,4,9] and
		entry.school_raw == FileAccess.get_file_as_bytes(proof.path_join("week1.SAV")) and
		FileAccess.get_sha256(entry.source_path) == audit.first_sha256,"loaded exact first-week slot"): return false
	click(374,57)
	if not require(entry.current.confirming,"first mission awaits confirmation"): return false
	click(456,404)
	if not await screen("sortie"): return false
	for page in 100:
		if entry.current.stage != "opening": break
		click(512,336)
	if not require(entry.current.stage == "notice","MAP01 objective before tactical clock"): return false
	click(512,336)
	var deadline := Time.get_ticks_msec()+8000
	while entry.current.stage == "active" and entry.current.session.elapsed == 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	if not require(entry.current.stage == "active" and entry.current.session.elapsed > 0,"running tactical clock"): return false
	click(26,172)
	return require(entry.current.command_member == 9 and entry.current.session.selected_id == 9,"third portrait selects student 9")


func strategies() -> Array:
	var result := []
	for character in [3,4,9]:
		var unit: Dictionary = entry.current.session.find_unit(character)
		if unit.get("character_id") != character or not unit.get("controllable",false): return []
		result.append(unit.get("ai_strategy",2))
	return result


func capture_buttons() -> PackedByteArray:
	var transform := root.get_final_transform()
	var window_id := root.get_window_id()
	var client := Rect2i(DisplayServer.window_get_position(window_id),DisplayServer.window_get_size(window_id))
	var client_point := Vector2i(transform * Vector2(PARK))
	if not require(bounds(client) == audit.geometry.client and root.has_focus(),"player window is focused and unmoved"): return PackedByteArray()
	# Windows warps within the focused client. Also deliver the motion to the
	# software-cursor control even when the OS pointer is already parked there.
	DisplayServer.warp_mouse(client_point)
	motion(Vector2(client_point))
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	if not require(DisplayServer.mouse_get_position() == client.position+client_point and
		entry.screen == "sortie" and entry.current.stage == "active" and entry.current.pointer == Vector2(PARK),
		"hardware and software pointers parked outside strategy buttons"): return PackedByteArray()
	var crop := Rect2i(transform * Rect2(BUTTON_STRIP))
	crop.position += client.position
	if not require(crop.size == BUTTON_STRIP.size and client.encloses(crop),"strategy strip is fully visible at native resolution"): return PackedByteArray()
	var picture := DisplayServer.screen_get_image_rect(crop)
	if not require(picture != null and picture.get_size() == BUTTON_STRIP.size,"read observed client strip"): return PackedByteArray()
	picture.convert(Image.FORMAT_RGB8)
	return picture.get_data()


func observe(index: int, strategy: int) -> bool:
	var session = entry.current.session
	var before := strategies()
	var trace_before: int = session.battle_trace().commands.size()
	var tick_before: int = session.elapsed
	click(BUTTON_CENTERS[strategy],667)
	var picture := await capture_buttons()
	if not require(picture.size() == BUTTON_STRIP.size.x*BUTTON_STRIP.size.y*3,"complete RGB button sample"): return false
	var after := strategies()
	var trace: Dictionary = session.battle_trace()
	var added: Array = trace.commands.slice(trace_before)
	if not require(entry.current.command_member == 9 and session.selected_id == 9 and
		after == [before[0],before[1],strategy],"step %d changes only student 9" % index): return false
	if before[2] == strategy:
		if not require(added.is_empty(),"repeated strategy adds no command"): return false
	else:
		if not require(added.size() == 1 and added[0].slice(1) == [18,9,strategy],"step %d records selected strategy once" % index): return false
	if not require(session.elapsed > tick_before and not trace.overflow,"battle continued while capturing step %d" % index): return false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(picture)
	audit.observations.append({"from":before,"to":after,"clicked":strategy,"clock":session.elapsed,
		"tick_before":tick_before,"commands_added":added,"offset":strips.size(),"rgb_sha256":digest.finish().hex_encode()})
	strips.append_array(picture)
	return true


func leave_sortie() -> bool:
	click(50,15)
	if not require(entry.current.stage == "retreat","return to title prompts before retreating"): return false
	click(569,390)
	if not await screen("title"): return false
	click(313,572)
	var deadline := Time.get_ticks_msec()+10000
	while not entry.current.confirming_exit and Time.get_ticks_msec() < deadline: await process_frame
	if not require(entry.current.confirming_exit,"title exit confirmation after retreat"): return false
	click(455,390)
	return true


func _run() -> void:
	proof = OS.get_environment("APRIL_PROOF").replace("\\","/").simplify_path()
	var profile := OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	var requested := OS.get_environment("APRIL_FLOW_SIZE")
	var args := OS.get_cmdline_user_args()
	mode = "stances"
	if args.size() != 1 or args[0] != mode or requested not in ["1024x768","1360x768"] or not proof.is_absolute_path() or not profile.begins_with(proof.to_lower().trim_suffix("/")+"/"):
		printerr("Use the completed April profile, APRIL_FLOW_SIZE and -- stances.")
		quit(2)
		return
	expected_size = Vector2i(int(requested.get_slice("x",0)),768)
	audit = {"pid":OS.get_process_id(),"renderer":DisplayServer.get_name(),"checks":{},"frames":{},
		"inputs":[],"observations":[],"strip_rect":bounds(BUTTON_STRIP),"cursor":pair(PARK)}
	# The Python runner verifies this boot's qualification before launching Godot.
	if not require(DisplayServer.get_name() == "Windows" and OS.get_environment("COMPUTERNAME").to_upper() == "CHAOMOFA-WORKER" and
		FileAccess.file_exists("C:/ChaomofaWorker/isolation-qualified.json"),"qualified guest cursor environment"): return
	for previous in ["new","resume","resume-first"]:
		var receipt = JSON.parse_string(FileAccess.get_file_as_string(proof.path_join(previous+".json")))
		if not require(receipt is Dictionary and int(receipt.pid) != OS.get_process_id(),"fresh process after "+previous): return
		if previous == "new": audit.first_sha256 = receipt.week1.sha256
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	if not require(scene == "res://game_entry.tscn" and change_scene_to_file(scene) == OK,"configured player entry"): return
	await scene_changed
	entry = current_scene
	await process_frame
	if not geometry() or not await enter_first_sortie(): return
	audit.initial = strategies()
	if not require(audit.initial == [2,2,2],"three initial stationary student strategies"): return
	var selections := [0,1,2,3,3,audit.initial[2]]
	for i in selections.size():
		if not await observe(i,selections[i]): return
	if not await leave_sortie(): return
	audit.input_count = sequence
	var pixels := FileAccess.open(proof.path_join("stance-buttons.rgb"),FileAccess.WRITE)
	if not require(pixels != null and pixels.store_buffer(strips),"persist six observed strategy strips"): return
	pixels.close()
	var report := FileAccess.open(proof.path_join("stances.json"),FileAccess.WRITE)
	if not require(report != null,"write strategy receipt"): return
	report.store_string(JSON.stringify(audit,"\t"))
	report.close()
	await create_timer(12.0).timeout
	require(false,"title failed to exit")
