extends "./verify_shared_sortie_orders.gd"
## Reproduce the actual guest mouse times through the shared battle view, from the same school save.

func cells(session) -> Array:
	var result:=[]
	for person in session.controlled_units():result.append([person.cell.x,person.cell.y])
	return result

func run_path(entry, save_path: String, reference: Dictionary, stop_count: int) -> void:
	entry._load_slot(save_path)
	entry._depart()
	view=entry.current
	if not check(entry.screen=="sortie" and view.session.scene_id==1,"MAP01 opening"):return
	view.set_process(false)
	await process_frame
	for page in 100:
		if view.stage=="active":break
		click(Vector2(702,487))
	var s=view.session
	if not check(view.stage=="active","opening pages"):return
	var bounds:=Rect2()
	for u in s.controlled_units():
		var box:Rect2=view.field.hit_rect(u)
		bounds=box if not bounds.has_area() else bounds.merge(box)
	drag(view.BATTLEFIELD.position+bounds.position-Vector2(5,5),view.BATTLEFIELD.position+bounds.end+Vector2(5,5))
	if not check(view.selected_members==[3,4,9],"three selected students"):return
	var input_index:=0
	var stop_index:=0
	var previous:int=s._placement_rotation
	var rotations:=[]
	var latched:=[]
	var hx:=1.0/(2.0*float(s.catalog.interaction.logic_hz))
	for clock in range(int(reference.stops[stop_count-1][0])+1):
		if input_index<reference.actions.size() and clock==int(reference.actions[input_index].clock):
			var action:Dictionary=reference.actions[input_index]
			var target:=Vector2i(action.cell[0],action.cell[1])
			var before:int=s._trace.size()
			click(view.field_point(target),MOUSE_BUTTON_RIGHT)
			var owners:=[]
			for command in s._trace.slice(before):
				if command[1]==3 and command.slice(3,5)==[target.x,target.y]:owners.append(command[2])
			latched.append([clock,action.cell,owners])
			check(owners==[3,4,9],"all three receive right click "+str(action.cell))
			input_index+=1
		if stop_index<reference.stops.size() and clock==int(reference.stops[stop_index][0]):
			var expected:Array=reference.stops[stop_index][2]
			var result:=cells(s)
			print("MAP01 ",reference.name," clock ",clock," cells ",result," expected ",expected," map counter ",s._placement_rotation)
			check(result==expected,"continuous native landings at "+str(clock))
			stop_index+=1
		if s._ending_phase=="event20":
			view._sync()
			for page in 100:
				if view.stage!="event":break
				click(Vector2(702,487))
		if not check(s._ending_phase=="active","field stopped at "+str(clock)):return
		s.advance(hx)
		if previous!=s._placement_rotation:
			rotations.append([clock+1,previous,s._placement_rotation])
			previous=s._placement_rotation
	print("Mouse ",latched,"; allocator transitions ",rotations)
	view._leave()
	await process_frame

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [2,3,4]:quit(2);return
	var reference:Dictionary=preload("res://sim/all_result_role_replay.gd")._integers(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
	if reference.get("save")!=FileAccess.get_sha256(args[0]):quit(2);return
	root.content_scale_size=Vector2i(1024,768)
	root.size=Vector2i(1024,768)
	var entry=preload("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	var selected_route: String=args[2] if args.size()>=3 else "nativeRally2"
	var stops:=4 if args.size()==4 and args[3]=="--fourth" else 3
	var tested:=false
	for route in reference.routes:
		if route.name==selected_route:
			await run_path(entry,args[0],route,stops)
			tested=true
	if not tested:quit(2);return
	entry.audio.stop_all()
	entry.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	quit(1 if failed else 0)
