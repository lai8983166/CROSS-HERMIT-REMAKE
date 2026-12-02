extends SceneTree
## Real viewport input, original first-week data, and replay of the resulting
## individual orders. No desktop pointer or window input is used.
const Battle := preload("res://ui/player_first_battle.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
const Record := preload("res://sim/school_battle_record.gd")
var view := Battle.new()
var campaign := Campaign.new()
var failures := 0


func _initialize() -> void: call_deferred("run")


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr(description)


func motion(at: Vector2, held := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.button_mask = held
	root.push_input(event,false)


func button(point: Vector2, which: MouseButton, down: bool, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = root.get_final_transform()*point
	event.button_index = which
	event.pressed = down
	event.ctrl_pressed = ctrl
	root.push_input(event,false)


func click(point: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	button(point,which,true)
	button(point,which,false)


func drag(from: Vector2, to: Vector2) -> void:
	button(from,MOUSE_BUTTON_LEFT,true)
	motion(root.get_final_transform()*to,MOUSE_BUTTON_MASK_LEFT)
	check(view.selecting and view._selection_rect().has_area(),"Missing rubber band")
	button(to,MOUSE_BUTTON_LEFT,false)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not campaign.load_origin(args[0]): quit(2); return
	root.content_scale_size = Vector2i(1024,768)
	root.size = Vector2i(1360,768)
	var entry := preload("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	entry._mount(view,"sortie")
	await process_frame
	var data := OS.get_environment("CROSS_HERMIT_DATA")
	if data.is_empty(): data = ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	if not view.open(campaign.departure(),data): quit(2); return
	view.set_process(false)
	while view.stage=="opening": click(Vector2(702,487))
	check(view.stage=="notice" and view._inspected_member().is_empty(),"Unexpected initial status")
	click(Vector2(512,336))
	var original := view.camera
	var party := view.session.controlled_units()
	var p: Vector2 = view.field_point(party[0].cell)
	click(Vector2(26,172))
	check(view.selected_members==[9] and view._inspected_member().character_id==9,"Third roster portrait")
	click(p-Vector2(0,15))
	check(view.selected_members==[3] and view._inspected_member().character_id==3,"Scene character click")
	var first := p-Vector2(58,75)
	var last := p+Vector2(60,22)
	drag(last,first)
	check(view.selected_members==[3,4,9] and view.field.selection_ids==view.selected_members,"Reversed field box missed party")
	click(Vector2(594,667))
	for member in party: check(member.ai_strategy==3,"Group stance skipped student %d"%member.instance_id)
	var destination := Vector2i(31,22)
	click(view.field_point(destination),MOUSE_BUTTON_RIGHT)
	var commands: Array = view.session.battle_trace().commands.filter(func(row):return row[1]==3)
	check(commands.map(func(row):return row[2])==[3,4,9],"One field move per selected student")
	for member in party:
		check(not member.path.is_empty() and member.destination==destination,
			"Group member %d did not receive native shared goal (1008,360)"%member.instance_id)
	var trace := view.session.battle_trace()
	var fresh := Battle.Sortie.new()
	check(fresh.open(campaign.departure()) and Record.run_trace(fresh,trace).supported and fresh.battle_trace()==trace,"Group order replay")
	for member in party:
		check(fresh.find_unit(member.instance_id).destination==member.destination,"Replayed target")
	for tick in 45: fresh.tick()
	for member in party:
		check(fresh.find_unit(member.instance_id).cell!=member.cell,"Student failed to move on the replayed group order")
	click(Vector2(200,480))
	check(view.selected_members.is_empty() and view._inspected_member().is_empty(),"Blank field did not clear selection")
	drag(Vector2(9,37),Vector2(47,129))
	check(view.selected_members==[3,4],"Roster box included wrong rows")
	click(Vector2(26,172))
	check(view.selected_members==[9],"Single portrait did not replace group")
	button(Vector2(26,56),MOUSE_BUTTON_LEFT,true,true)
	button(Vector2(26,56),MOUSE_BUTTON_LEFT,false,true)
	check(view.selected_members==[3,9],"Additive roster selection")
	# The entry filters letterbox events ahead of GUI mouse capture. Model
	# release without a final motion, window leave/focus loss, and re-entry
	# when Windows reports the released button only in the new motion mask.
	for cancel in ["bar-release","bar-motion","leave","focus-loss","re-entry"]:
		button(first,MOUSE_BUTTON_LEFT,true)
		motion(root.get_final_transform()*last,MOUSE_BUTTON_MASK_LEFT)
		check(view.selecting,"No capture before "+cancel)
		match cancel:
			"bar-release": button(Vector2(1024,320),MOUSE_BUTTON_LEFT,false)
			"bar-motion": motion(root.get_final_transform()*Vector2(-1,320),MOUSE_BUTTON_MASK_LEFT)
			"leave": root.mouse_exited.emit()
			"focus-loss": root.focus_exited.emit()
			"re-entry": motion(root.get_final_transform()*Vector2(500,320))
		check(not view.selecting and view.held_buttons==0 and view.selected_members==[3,9],
			"Cancelled input left capture or changed selection: "+cancel)
		if cancel!="bar-release": button(last,MOUSE_BUTTON_LEFT,false)
		motion(root.get_final_transform()*Vector2(512,320))
	click(Vector2(26,172))
	check(view.selected_members==[9],"Portrait click after cancelled drags")
	motion(root.get_final_transform()*Vector2(1022,320))
	button(Vector2(1022,320),MOUSE_BUTTON_WHEEL_UP,true)
	view._process(1.0/30.0)
	check(view.camera==original,"Scrolling began inside native right edge")
	motion(root.get_final_transform()*Vector2(1023,320))
	view._process(1.0/60.0)
	check(view.camera.x>original.x and view.camera.y==original.y,"Parked pointer did not pan right")
	motion(root.get_final_transform()*Vector2(1024,320))
	var before := view.camera
	view._process(1.0/30.0)
	check(view.camera==before,"Pillarbox continued camera movement")
	motion(root.get_final_transform()*Vector2(512,767))
	view._process(4.0)
	check(view.camera.y==968,"Bottom HUD edge or map clamp")
	motion(root.get_final_transform()*Vector2(0,0))
	view._process(4.0)
	check(view.camera==Vector2.ZERO,"Diagonal scroll or upper-left clamp")
	click(Vector2(45,15))
	motion(root.get_final_transform()*Vector2(1023,767))
	view._process(1.0/30.0)
	check(view.camera==Vector2.ZERO and view.stage=="retreat","Menu moved the scene")
	print("MAP01 selection, panel, group orders, replay and physical widescreen edges: ",failures," failures")
	quit(0 if failures==0 else 1)
