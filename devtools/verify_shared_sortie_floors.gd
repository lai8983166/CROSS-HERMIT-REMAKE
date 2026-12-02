extends SceneTree
## Reconstruct July 4 at school and follow the authenticated MAP14 orders into MAP15.
const Battle := preload("res://ui/player_sortie_battle.gd")
const Record := preload("res://sim/school_battle_record.gd")
const Roles := preload("res://sim/all_result_role_replay.gd")
const SCHOOL_SHA := "ec60f7b3f2b8ccd7894c25647d569b5bb759168f9d90aa5985d2c5fccc8c3b7d"
const TRACE_PATH := "res://sim/tests/mandatory_fourteen_dungeon_trace.json"
const TRACE_SHA := "a869ae313aa0b819df85c5a6ba0634d7cab4f3c440ea80f9da79a87b99f42717"
var output_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func fail(message: String) -> bool:
	printerr(message)
	quit(1)
	return false

func click(viewport: Viewport, point: Vector2) -> void:
	var screen_point := viewport.get_final_transform()*point
	var motion := InputEventMouseMotion.new()
	motion.position=screen_point
	viewport.push_input(motion,false)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=screen_point
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed=down
		viewport.push_input(event,false)

func press(control: Button) -> bool:
	if not control or not control.is_visible_in_tree() or control.disabled:return fail("School action unavailable")
	var parent:=control.get_parent()
	while parent and not parent is Viewport:
		if parent is ScrollContainer:parent.ensure_control_visible(control)
		parent=parent.get_parent()
	await process_frame
	var at:=control.get_global_rect().get_center()
	click(control.get_viewport(),at)
	return true

func battle_click(view: Battle, logical: Vector2) -> void:
	var factor:=minf(view.size.x/1024.0,view.size.y/768.0)
	click(view.get_viewport(),view.get_global_rect().position+(view.size-Vector2(1024,768)*factor)/2+logical*factor)

func capture(label: String) -> bool:
	if output_dir.is_empty():return true
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	return not image.is_empty() and image.save_png(output_dir.path_join(label+".png"))==OK

func party(s) -> Dictionary:
	var data:={}
	for u in s.controlled_units():
		data[u.instance_id]=[u.character_id,u.source_state,u.limits.duplicate(true),u.input.equipped_skills.duplicate()]
	return data

func submit_school(school) -> bool:
	var panel=school.postbattle_panel
	var depart: Button=panel.find_child("depart",true,false)
	if not await press(depart):return false
	var dialog:ConfirmationDialog=panel.commit_dialog
	if not dialog.visible:return fail("Departure confirmation did not open")
	for i in 3:await process_frame
	var confirm:=dialog.get_ok_button()
	if not confirm.is_visible_in_tree():return fail("School confirmation layout unavailable")
	confirm.grab_focus()
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_SPACE
		key.pressed=down
		dialog.push_input(key,true)
	await process_frame
	if school.model.stage()!="sortie_pending":return fail("School departure stage "+school.model.stage()+", modal visible "+str(dialog.visible)+", message "+school._message)
	return await press(panel.find_child("play_sortie",true,false))

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,2] or FileAccess.get_sha256(args[0])!=SCHOOL_SHA or FileAccess.get_sha256(TRACE_PATH)!=TRACE_SHA:quit(2);return
	if args.size()==2:
		output_dir=args[1]
		if DisplayServer.get_name()=="headless" or DirAccess.make_dir_recursive_absolute(output_dir)!=OK:quit(2);return
	var trace: Dictionary=Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(TRACE_PATH)))
	var school = load("res://school_playground.tscn").instantiate()
	school.auto_load=false
	school.autosave=false
	root.add_child(school)
	school.model.replay_progress=func(i,count):
		if i%100==0:print("School commands ",i,"/",count)
		return true
	if not school.model.load_week_state(args[0]).supported or school.model.export_save().state_sha256!="9edcc29f95200b70fc8da0c1f558c59bc39f376fdcbddc888a152d51639704b7":
		fail("July-four school replay rejected");return
	if not output_dir.is_empty():
		var post:Dictionary=school.model.read_postbattle()
		var handoff_file:=FileAccess.open(output_dir.path_join("school-handoff.json"),FileAccess.WRITE)
		if not handoff_file:fail("Cannot save the authenticated development checkpoint");return
		var prepared:Dictionary=Battle.Sortie.Adventures.submit(post.bundle,post.planning.ledger)
		if not prepared.get("supported",false):fail("School preparation rejected");return
		handoff_file.store_string(JSON.stringify(prepared.handoff))
		handoff_file.close()
	school._restore_view()
	school.refresh()
	await process_frame
	if not await submit_school(school):return
	var view:Battle=school.sortie_trial
	if not view or not view.is_visible_in_tree() or view.session.scene_id!=14:fail("School did not open the shared MAP14 view");return
	view.set_process(false)
	var first=view.session
	print("School departure accepted. Replaying the sealed MAP14 floor.")
	if not await capture("01-map14-opening"):fail("Could not capture MAP14 opening");return
	var handoff:Dictionary=first.departure.duplicate(true)
	var first_map: Texture2D=view.field.texture
	var result:=Record.run_trace(first,trace.floors[0])
	if not result.supported or first.battle_trace()!=trace.floors[0] or first.ending_sub!=2 or first.dungeon.escaped_id<0 or not first.can_descend():fail("MAP14 commands did not cross the actual exit: "+str(result));return
	var members:=party(first)
	var facts:Dictionary=first.result_inputs()
	var exit_role:int=first.dungeon.escaped_id
	view._sync()
	for step in 100:
		if view.stage=="results":break
		if view.stage not in ["ending","verdict"]:fail("Unexpected stage before descent: "+view.stage);return
		battle_click(view,Vector2(512,320))
	if view.stage!="results" or not await capture("02-map14-result"):fail("MAP14 results unavailable");return
	battle_click(view,view.DESCEND.get_center())
	var second=view.session
	if second==first or first.ready or not second.ready or second.scene_id!=15 or second.departure!=handoff or school.model.stage()!="sortie_pending":fail("Descent lost the original school sortie");return
	if second.completed_floor_facts!=[facts] or second.completed_floor_traces!=[trace.floors[0]] or party(second)!=members:fail("MAP14 facts, orders or party did not survive descent");return
	if view.field.session!=second or view.field.texture==first_map or second.catalog.atlas!="res://assets/school_dungeon_15/map15.png" or second.catalog.actors.size()!=64:fail("MAP15 map or templates did not replace MAP14");return
	for step in 100:
		if view.stage=="active":break
		if view.stage not in ["opening","notice"]:fail("Unexpected MAP15 opening stage: "+view.stage);return
		battle_click(view,Vector2(512,320))
	if view.stage!="active":fail("MAP15 did not yield control");return
	if second.catalog.regions["1"]!=[21766,21767,21768,21893,21894,21895,22021,22022] or not view.objective_menu.visible:fail("MAP15 exit unavailable");return
	if not await capture("03-map15-active"):fail("Could not capture MAP15");return
	var enemy:Dictionary=second.find_unit(1230)
	if enemy.get("character_id")!=378 or enemy.cell!=Vector2i(26,159) or enemy.side!=5:fail("MAP15 deployed enemy mismatch");return
	var exit_point:=Vector2(6*32+16,171*16+8)
	view.objective_menu.about_to_popup.emit()
	var objectives:PopupMenu=view.objective_menu.get_popup()
	if objectives.get_item_index(1)<0 or Battle.Objectives.position(second,1)!=exit_point:fail("MAP15 exit menu does not locate its source region");return
	objectives.id_pressed.emit(1)
	if view.camera!=Vector2(0,exit_point.y-view.BATTLEFIELD.size.y/2):fail("MAP15 objective camera did not move to the exit");return
	print("MAP14 -> MAP15: ",trace.floors[0].commands.size()," orders, ",trace.floors[0].ticks," ticks, exit role ",exit_role,", grade ",facts.result_selector,", party ",members.keys(),", MAP15 templates ",second.catalog.actors.size(),", first-floor history ",second.completed_floor_traces.size())
	quit(0)
