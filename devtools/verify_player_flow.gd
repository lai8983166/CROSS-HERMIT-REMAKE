extends "verify_player_april.gd"
## Run inside the qualified Windows guest with an unobstructed client area.
## Both verifier scripts must be siblings. Each requested size gets its own APRIL_PROOF.

const ART := Vector2i(1024,768)
var expected_size := Vector2i.ZERO
var content := Rect2i()
var inputs: FileAccess
var sequence := 0
var check_first_story_space := false
var growth_review := false


func pair(value: Vector2i) -> Array:
	return [value.x,value.y]


func bounds(rect: Rect2i) -> Array:
	return pair(rect.position) + pair(rect.size)


func require(ok: bool, label: String) -> bool:
	if audit.has("checks"):
		audit.checks[label] = ok
	if not ok and inputs and inputs.is_open():
		inputs.flush()
	return super(ok,label)


func state() -> Dictionary:
	var view: Control = entry.current
	var row := {"screen":entry.screen}
	match entry.screen:
		"opening":
			if view is VideoStreamPlayer: row.video_position = view.stream_position
			else: row.film_tick = view.tick
		"title":
			row.merge({"focus":view._key_focus,"selected":view._selected,"exit":view.confirming_exit,
				"ready":view.allows_idle()})
		"load": row.merge({"rows":view._entries.size(),"selection":view._selection})
		"story":
			row.merge({"chapter":entry.cycle.player.chapter,"card":view.chapter_card,
				"cursor":entry.cycle.player.cursor,"page":entry.cycle.player.page_indices.duplicate()})
		"workroom": row.merge({"week":view.week,"map":view.map_open})
		"school": row.merge({"date":entry.school_fields.date,"confirming":view.confirming})
		"save": row.merge({"rows":view.entries.size(),"prompt":view.prompt,"selection":view.selected})
		"sortie":
			row.merge({"stage":view.stage,"clock":view.session.elapsed,"selected":view.session.selected_id,
				"commands":view.session._trace.size(),"camera":pair(view.camera)})
		"growth": row.page = view.page
	return row


func record(row: Dictionary, before: Dictionary) -> void:
	sequence += 1
	row.merge({"n":sequence,"msec":Time.get_ticks_msec(),"before":before,"after":state()})
	inputs.store_line(JSON.stringify(row))


func motion(point: Vector2, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = mask
	root.push_input(event,false)


func button_edge(point: Vector2i, button: MouseButton, down: bool, mask: int) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = down
	event.button_mask = mask
	root.push_input(event,false)


func client_click(point: Vector2i, button := MOUSE_BUTTON_LEFT, probe := "") -> void:
	var before := state()
	var player := Vector2i((root.get_final_transform().affine_inverse() * Vector2(point)).floor())
	motion(Vector2(point))
	for down in [true,false]:
		# Godot localizes these client pixels exactly as it does a Window mouse event.
		var mask := MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		button_edge(point,button,down,mask if down else 0)
	var row := {"kind":"click","button":button,"client":pair(point),"player":pair(player)}
	if not probe.is_empty(): row.probe = probe
	record(row,before)


func probe_click(label: String, x: int, y: int, button := MOUSE_BUTTON_LEFT) -> void:
	client_click(Vector2i(root.get_final_transform() * Vector2(x,y)),button,label)


func bar_checks(label: String, y: int, button := MOUSE_BUTTON_LEFT) -> bool:
	if content.position.x == 0: return true
	var before := state()
	for x in [content.position.x-1,content.end.x]:
		client_click(Vector2i(x,y),button,label)
		if not require(state() == before,label+" rejects both lateral bars"): return false
	return true


func inert_corner(label: String, button := MOUSE_BUTTON_LEFT) -> bool:
	var before := state()
	probe_click(label,1023,767,button)
	return require(state() == before,label+" leaves state intact at bottom-right")


func growth_capture_check() -> bool:
	if content.position.x == 0: return true
	# Holding a second button retains GUI mouse capture outside the artwork.
	var edges := [[512,2,true,2],[-1,1,true,3],[-1,1,false,2],
		[1024,1,true,3],[1024,1,false,2],[512,2,false,0]]
	var held := 0
	for edge: Array in edges:
		var before := state()
		var point := Vector2i(root.get_final_transform() * Vector2(edge[0],384))
		motion(Vector2(point),held)
		held = edge[3]
		button_edge(point,edge[1],edge[2],held)
		record({"kind":"button","probe":"growth captured bars","client":pair(point),"player":[edge[0],384],
			"button":edge[1],"pressed":edge[2],"mask":held},before)
		if not require(state() == before,"captured mouse ignores growth bars"): return false
	return true


func click(x: int, y: int, button := MOUSE_BUTTON_LEFT) -> void:
	if entry.screen == "growth" and Vector2i(x,y) == Vector2i(570,746):
		probe_click("growth review",x,y)
		growth_review = true
		return
	# The original return-office input is slightly left of the first visit's input.
	if entry.screen == "workroom" and entry.current.week == 2 and Vector2i(x,y) == Vector2i(917,741):
		x = 914
		y = 740
	elif entry.screen == "sortie" and entry.current.stage == "opening" and Vector2i(x,y) == Vector2i(513,337):
		x = 512
		y = 336
	elif entry.screen == "sortie" and entry.current.stage in ["event","ending"] and Vector2i(x,y) == Vector2i(512,336):
		# guest.py's observe-battle clicks here when the script requests confirmation.
		x = 702
		y = 487
	client_click(Vector2i(root.get_final_transform() * Vector2(x,y)),button)


func key(code: Key) -> void:
	if check_first_story_space and entry.screen == "story" and code == KEY_SPACE:
		check_first_story_space = false
		var original_page: Array = entry.cycle.player.page_indices.duplicate()
		send_key(code)
		# CHAPTER003 KEYWAITs at 0xb6 and 0xd4 separate these two sets of lines.
		require(entry.screen == "story" and original_page == [0,1,2] and entry.cycle.player.page_indices == [3,4,5],
			"one Space advances exactly one original story page")
		return
	if entry.screen == "growth" and code == KEY_SPACE:
		# The native growth loop used the guest driver's mouse-based advance action.
		if growth_review:
			var previous: int = entry.current.page
			probe_click("growth review",1023,767)
			require(entry.screen == "growth" and entry.current.page == previous+1,"canvas corner advances one award page")
		else: click(702,487)
		return
	send_key(code)


func send_key(code: Key, probe := "") -> void:
	var before := state()
	super.key(code)
	var row := {"kind":"key","key":OS.get_keycode_string(code)}
	if not probe.is_empty(): row.probe = probe
	record(row,before)


func geometry() -> bool:
	var window_id := root.get_window_id()
	var client := Rect2i(DisplayServer.window_get_position(window_id),DisplayServer.window_get_size(window_id))
	var monitor := DisplayServer.window_get_current_screen(window_id)
	var desktop := Rect2i(DisplayServer.screen_get_position(monitor),DisplayServer.screen_get_size(monitor))
	var transform := root.get_final_transform()
	content = Rect2i(transform * Rect2(Vector2.ZERO,Vector2(ART)))
	audit.geometry = {"client":bounds(client),"desktop":bounds(desktop),"content":bounds(content),
		"viewport":bounds(Rect2i(root.get_visible_rect())),"texture":pair(root.get_texture().get_size()),
		"window_mode":DisplayServer.window_get_mode(window_id),
		"transform":[[transform.x.x,transform.x.y],[transform.y.x,transform.y.y],[transform.origin.x,transform.origin.y]],
		"input":"client pixels via Window.push_input(local_coords=false)","capture":"DisplayServer.screen_get_image_rect(client)"}
	return require(client.size == expected_size and desktop.encloses(client),"visible client matches requested size") and require(
		content == Rect2i((expected_size-ART)/2,ART) and root.get_visible_rect() == Rect2(Vector2.ZERO,Vector2(ART)),
		"centered original artwork in observed window transform")


func capture(label: String) -> Image:
	await create_timer(0.32).timeout
	await RenderingServer.frame_post_draw
	var id := root.get_window_id()
	var client := Rect2i(DisplayServer.window_get_position(id),DisplayServer.window_get_size(id))
	if not require(bounds(client) == audit.geometry.client,"client geometry stable at "+label): return null
	var image := DisplayServer.screen_get_image_rect(client)
	if not require(image != null and image.get_size() == expected_size,"client pixels at "+label): return null
	if not require(image.save_png(proof.path_join(label+".png")) == OK,"write "+label): return null
	audit.frames[label] = {"client":bounds(client),"content":bounds(content),"state":state(),"after_input":sequence}
	return image


func saved_slot_checks(normal: Image) -> bool:
	var menu: Control = entry.current
	var path: String = entry.source_path
	var sha := FileAccess.get_sha256(path)
	var writes := [0]
	menu.stored.connect(func(_path): writes[0] += 1)
	probe_click("save selection",836,319)
	if not require(menu.selected == 0 and menu.filename == menu.entries[0].name,"save list lower-right pixel selects stored row"): return false
	motion(root.get_final_transform() * Vector2(900,620))
	var selected := await capture("save-selected")
	if not selected: return false
	var regions := {"selected row":Rect2i(173,306,664,13),"enabled Delete":Rect2i(444,243,141,31)}
	for name_ in regions:
		var box: Rect2i = regions[name_]
		box.position += content.position
		if not require(selected.get_region(box).get_data() != normal.get_region(box).get_data(),
			"visible change to "+name_): return false
	probe_click("save overwrite cancel",293,257)
	if not require(menu.prompt == 7,"selected slot requests overwrite confirmation"): return false
	if not bar_checks("save overwrite",404): return false
	probe_click("save overwrite cancel",619,419)
	if not require(menu.prompt == 0,"overwrite No lower-right pixel returns to list"): return false
	probe_click("save delete cancel",500,258)
	if not require(menu.prompt == 8,"selected slot enables Delete confirmation"): return false
	send_key(KEY_ESCAPE,"save delete cancel")
	audit.save_cancel = {"before_sha256":sha,"after_sha256":FileAccess.get_sha256(path),"writes":writes[0],
		"entries":Saves.entries().size()}
	return require(entry.screen == "save" and menu.prompt == 0 and writes[0] == 0 and audit.save_cancel.entries == 1
		and audit.save_cancel.after_sha256 == sha,"canceling overwrite and delete preserves the slot")


func frame(label: String) -> void:
	var image := await capture(label)
	if not image: return
	match label:
		"chapter-003":
			if not bar_checks("story",384) or not inert_corner("story secondary click",MOUSE_BUTTON_RIGHT): return
			check_first_story_space = true
		"first-office":
			# The source map button includes (795,756) and excludes (796,757).
			probe_click("workroom bounds",1023,767)
			probe_click("workroom bounds",796,757)
			if not require(entry.screen == "workroom" and not entry.current.map_open,"workroom bottom and outside button are inert"): return
			probe_click("workroom bounds",795,756)
			if not require(entry.current.map_open,"workroom button lower-right pixel opens map"): return
			send_key(KEY_ESCAPE,"workroom map cancel")
			require(entry.screen == "workroom" and not entry.current.map_open,"Escape returns to workroom")
		"week1-saved":
			await saved_slot_checks(image)
		"objective":
			# The parent advances only the ordinary battle _process(delta) while waiting.
			# Disable the parallel wall clock so capture latency cannot shift field orders.
			entry.current.set_process(false)
			audit.clock = {"source":"MAP01 _process(delta), real-time callback disabled at notice",
				"until_orders_step_seconds":0.25,"after_orders_step_seconds":1.0,"notice":entry.current.session.elapsed}
			if not bar_checks("battle notice",336) or not inert_corner("battle notice secondary click",MOUSE_BUTTON_RIGHT): return
		"orders","verdict":
			audit.clock[label] = entry.current.session.elapsed
			if not bar_checks("battle "+label,319) or not inert_corner("battle "+label): return
			if label == "orders":
				if not bar_checks("battle order",319,MOUSE_BUTTON_RIGHT): return
				if not inert_corner("battle order",MOUSE_BUTTON_RIGHT): return
				await skill_selection_check(image)
		"results":
			if not bar_checks("results",727) or not inert_corner("results"): return
			probe_click("results Continue boundary",686,745)
			require(entry.screen == "sortie" and entry.current.stage == "results","Continue excludes first pixel beyond its right edge")
		"growth":
			if not bar_checks("growth",384) or not inert_corner("growth secondary click",MOUSE_BUTTON_RIGHT): return
			growth_capture_check()


func skill_selection_check(original: Image) -> void:
	var battle = entry.current
	var member: int = battle.command_member
	var skills: Array = battle.session.find_unit(member).input.equipped_skills
	var commands: Array = battle.session.battle_trace().commands.duplicate(true)
	if not require(member == 9 and skills[0] > 0 and skills[1] > 0,"both equipped skill slots belong to the selected defender"): return
	probe_click("skill selection",430,626)
	probe_click("skill selection",516,626)
	if not require(battle.skill_modes[member] and battle.selected_slots[member]==1,"second equipped skill can be selected"): return
	var selected := await capture("selected-skill")
	if not selected: return
	var slots := Rect2i(content.position+Vector2i(411,606),Vector2i(128,41))
	if not require(original.get_region(slots).get_data()!=selected.get_region(slots).get_data(),"selection changes the skill toolbar"): return
	probe_click("skill selection",480,626)
	probe_click("skill selection",430,626)
	require(not battle.skill_modes[member] and battle.session.battle_trace().commands==commands,
		"reviewing equipped skills preserves all three field orders")


func screen(wanted: String) -> bool:
	if not await super(wanted): return false
	if mode == "new" and wanted == "save" and entry.school_fields.date == [4,1]:
		if not await capture("save-list"): return false
		if not bar_checks("empty save",257) or not inert_corner("empty save"): return false
		probe_click("empty save disabled Delete",500,258)
		if not require(entry.screen == "save" and entry.current.prompt == 0 and entry.current.selected == -1 and Saves.entries().is_empty(),
			"empty save Delete is disabled"): return false
	elif mode == "new" and wanted == "sortie":
		if not await capture("battle-opening"): return false
	return true


func story(until: String) -> bool:
	# The native run waits for the first card, then uses confirmation on dialogue.
	if entry.screen == "story" and entry.current.chapter_card and entry.cycle.player.chapter == "003":
		var deadline := Time.get_ticks_msec()+30000
		while entry.current.chapter_card and Time.get_ticks_msec() < deadline: await process_frame
		if not require(not entry.current.chapter_card and entry.current.page_text.begins_with("就在這被稱為愛爾梅納斯的大地一角，"),"first original line after timed card"): return false
	return await super(until)


func opening_check() -> bool:
	if not require(entry.screen == "opening","default cold opening"): return false
	if mode == "new":
		if content.position.x > 0:
			client_click(Vector2i(content.end.x,378),MOUSE_BUTTON_LEFT,"opening bar")
			if not require(entry.screen == "opening","right bar does not skip opening"): return false
		await create_timer(2.0).timeout
		if not await capture("cold-opening"): return false
	click(502,378)
	return await screen("title")


func title_route() -> bool:
	motion(root.get_final_transform() * Vector2(502,378))
	var idle_image := await capture("title")
	if not idle_image: return false
	# Check the sampled desktop belongs to the game, including its color channels.
	var texture := root.get_texture().get_image()
	var good := 0
	for x in range(100,1000,97):
		for y in range(70,700,93):
			var point := Vector2i(x,y)
			if idle_image.get_pixelv(content.position+point).to_html(false) == texture.get_pixelv(point).to_html(false): good += 1
	if not require(good >= 70,"static title agrees with independently rendered viewport"): return false
	audit.title_matching_samples = good
	var start := Time.get_ticks_msec()
	var first_input := sequence
	while entry.screen == "title" and Time.get_ticks_msec()-start < 160000: await process_frame
	if not require(sequence == first_input and entry.screen == "opening","unattended title enters opening"): return false
	audit.idle = {"elapsed_ms":Time.get_ticks_msec()-start,"input_before":first_input,"input_after":sequence}
	await create_timer(2.0).timeout
	if not await capture("idle-opening"): return false
	click(502,378)
	if not await screen("title"): return false
	click(313,539)
	if not await screen("load"): return false
	motion(root.get_final_transform() * Vector2(313,539))
	if not require(entry.current._entries.is_empty() and entry.current._selection == -1,"empty title load disables selection"): return false
	if not await capture("empty"): return false
	probe_click("empty LOAD",400,640)
	if not require(entry.screen == "load" and entry.current._selection == -1,"empty LOAD remains on list"): return false
	click(638,639)
	if not await screen("title"): return false
	motion(root.get_final_transform() * Vector2(638,639))
	var normal := await capture("cancel")
	if not normal: return false
	send_key(KEY_TAB,"title keyboard focus")
	var focused := await capture("title-focus")
	if not focused: return false
	var first_button := Rect2i(content.position+Vector2i(215,492),Vector2i(207,32))
	if not require(entry.current._key_focus == 0 and focused.get_region(first_button).get_data() != normal.get_region(first_button).get_data(),
		"keyboard focus visibly changes New Game button"): return false
	probe_click("title shared edge",422,505)
	if not require(entry.current._selected < 0 and entry.current.allows_idle(),"title shared button edge is excluded"): return false
	return true


func _run() -> void:
	proof = OS.get_environment("APRIL_PROOF").replace("\\","/").simplify_path()
	var user_path := OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() == 1 else ""
	var requested := OS.get_environment("APRIL_FLOW_SIZE")
	if mode not in ["new","resume","resume-first"] or requested not in ["1024x768","1360x768"] or not proof.is_absolute_path() or not user_path.begins_with(proof.to_lower().trim_suffix("/")+"/"):
		printerr("Set APRIL_FLOW_SIZE, APRIL_PROOF and an isolated child APPDATA; pass new, resume or resume-first.")
		quit(2)
		return
	expected_size = Vector2i(int(requested.get_slice("x",0)),768)
	visual = DisplayServer.get_name() == "Windows"
	audit = {"pid":OS.get_process_id(),"renderer":DisplayServer.get_name(),"pages":{},"checks":{},"frames":{}}
	if not require(visual,"Windows graphical run"): return
	inputs = FileAccess.open(proof.path_join(mode+"-inputs.jsonl"),FileAccess.WRITE)
	if not require(inputs != null,"input ledger opened"): return
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	if not require(scene == "res://game_entry.tscn","configured player main scene"): return
	# Let the normal SceneTree scene transition install the configured player entry.
	if not require(change_scene_to_file(scene) == OK,"instantiate default scene"): return
	await scene_changed
	entry = current_scene
	await process_frame
	if not geometry() or not await opening_check(): return
	if mode == "new":
		if not await title_route() or not await new_game(): return
	else:
		if not await resume(2 if mode == "resume" else 1): return
	if not require(entry.screen == "school","school before returning to title"): return
	if content.end.x < expected_size.x:
		for x in [0,content.position.x-1,content.end.x,expected_size.x-1]:
			client_click(Vector2i(x,17),MOUSE_BUTTON_LEFT,"school bars")
			if not require(entry.screen == "school" and not entry.current.confirming,"school ignores lateral bars"): return
	if mode == "resume-first":
		click(1023,17)
	else: click(970,17)
	if not await screen("title"): return
	if mode == "resume-first" and not require(entry.current.allows_idle(),"school rightmost pixel returns to title"): return
	click(313,572)
	var deadline := Time.get_ticks_msec()+10000
	while not entry.current.confirming_exit and Time.get_ticks_msec() < deadline: await process_frame
	if not require(entry.current.confirming_exit,"title exit confirmation"): return
	click(455,390)
	audit.input_count = sequence
	inputs.close()
	var file := FileAccess.open(proof.path_join(mode+".json"),FileAccess.WRITE)
	if not require(file != null,"write run receipt"): return
	file.store_string(JSON.stringify(audit,"\t"))
	file.close()
	await create_timer(12.0).timeout
	require(false,"title failed to exit")
