extends SceneTree
## Exercise the real battle viewport on both school saves. No desktop input.
const Common := preload("res://ui/player_sortie_battle.gd")
const Record := preload("res://sim/school_battle_record.gd")
var view: Common
var failed := false
var observed := {}
var order_index := 0

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, what: String) -> bool:
	if not ok:
		printerr("MAP",view.session.scene_id," ",what)
		failed = true
	return ok

func motion(at: Vector2, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform()*at
	event.button_mask = mask
	root.push_input(event,false)

func button(at: Vector2, which: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = root.get_final_transform()*at
	event.button_index = which
	event.button_mask = (1 << (which-1)) if down else 0
	event.pressed = down
	root.push_input(event,false)

func click(at: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	motion(at)
	button(at,which,true)
	button(at,which,false)

func drag(a: Vector2,b: Vector2) -> void:
	motion(a)
	button(a,MOUSE_BUTTON_LEFT,true)
	motion(b,MOUSE_BUTTON_MASK_LEFT)
	check(view.selecting and view._selection_rect().has_area(),"drag must show a selection rectangle")
	button(b,MOUSE_BUTTON_LEFT,false)

func goal(near: Vector2i, used: Array) -> Vector2i:
	if view.session.scene_id == 2 and not observed.is_empty():
		var cell: Array = observed.orders[order_index].cell
		return Vector2i(cell[0],cell[1])
	for r in range(1,12):
		for dy in range(-r,r+1):
			for dx in range(-r,r+1):
				if maxi(absi(dx),absi(dy)) != r: continue
				var c := near + Vector2i(dx,dy)
				var p := view.field_point(c)
				if Rect2(100,54,900,520).has_point(p) and c not in used and view.session.walkable(c) and view.session.at_cell(c).is_empty() and view.field.pick_unit(p-Common.BATTLEFIELD.position).is_empty():
					return c
	return Vector2i(-1,-1)

func orders(ids: Array, target: Vector2i) -> bool:
	if view.session.scene_id == 2 and not observed.is_empty():
		var row: Dictionary = observed.orders[order_index]
		order_index += 1
		if not check(row.cell == [target.x,target.y] and row.consumed != null,"expected original move %s, got %s" % [target,row]):return false
		while view.session.elapsed < int(row.before) and view.session._ending_phase == "active": view.session.tick()
	var untouched := {}
	for member in view.session.controlled_units():
		if member.instance_id not in ids:
			untouched[member.instance_id] = [member.cell,member.destination,member.target,member.path.duplicate()]
	var before: int = view.session.battle_trace().commands.size()
	click(view.field_point(target),MOUSE_BUTTON_RIGHT)
	var new_rows: Array = view.session.battle_trace().commands.slice(before)
	var owners := []
	for row in new_rows:
		if row[1] == 3 and Vector2i(row[3],row[4]) == target: owners.append(row[2])
	for member in view.session.controlled_units():
		if untouched.has(member.instance_id):
			check(untouched[member.instance_id] == [member.cell,member.destination,member.target,member.path],"split changed an unselected member")
	return check(owners == ids,"move to %s expected %s, observed %s" % [target,ids,new_rows])

func exercise(handoff: Dictionary) -> void:
	var party := view.session.controlled_units()
	var ids := party.map(func(u): return u.instance_id)
	if not check(ids.size()==3,"expected three students"): return
	var center: Vector2i = party[0].cell
	click(view.mini_point(center))
	var bounds := Rect2()
	for unit in party:
		var hit := view.field.hit_rect(unit)
		hit.position += Common.BATTLEFIELD.position
		bounds = hit if not bounds.has_area() else bounds.merge(hit)
	drag(bounds.end,bounds.position)
	if not check(view.selected_members == ids and view.field.selection_ids == ids,"box on actual sprites"): return
	var destinations := []
	var first := goal(center,[])
	if not check(first.x>=0,"no visible group goal") or not orders(ids,first): return
	destinations.append(first)
	if view.session.scene_id != 2 or observed.is_empty():
		for tick in 8: view.session.tick()
	click(view._roster_position(1)+Vector2(21,22))
	if not check(view.selected_members == [ids[1]] and view._inspected_member().instance_id == ids[1],"split and inspect"):return
	var support := goal(center,destinations)
	if not orders([ids[1]],support): return
	destinations.append(support)
	var redirect := goal(center,destinations)
	if not orders([ids[1]],redirect): return
	destinations.append(redirect)
	drag(view._roster_position(2)+Vector2(45,45),view._roster_position(0)+Vector2(6,4))
	if not check(view.selected_members==ids,"regroup from three portraits"):return
	var rally := goal(center,destinations)
	if not orders(ids,rally): return
	var replay = Common.Sortie.new()
	var trace := view.session.battle_trace()
	var played: bool = replay.open(handoff) and Record.run_trace(replay,trace).supported
	check(played and replay.battle_trace()==trace,"fresh replay of issued commands")
	for unit in party:
		var other: Dictionary = replay.find_unit(unit.instance_id)
		check(not other.is_empty() and other.destination==unit.destination and other.cell==unit.cell,"replayed unit goal and position")
	replay.close()
	var settled := []
	for tick in 240:
		view.session.tick()
		if party.all(func(u):return u.path.is_empty()): break
	var occupied := {}
	for unit in party:
		settled.append([unit.instance_id,unit.cell.x,unit.cell.y])
		occupied[unit.cell] = true
	check(occupied.size()==party.size(),"rally must leave three distinct occupied cells")
	if view.session.scene_id == 2 and not observed.is_empty():
		var original: Array=observed.snapshots.settled.units.map(func(u):return [u.role,u.cell[0],u.cell[1]])
		check(original==settled,"final cells must match the original per role at the recorded command clocks")
		print("MAP02 original at recorded command clocks ",original," remake ",settled)
	var before := view.camera
	var edge := Vector2(1023,400) if before.x < view.session.field_width*32-1024 else Vector2(0,400)
	motion(edge)
	view._scroll_edges(0.05)
	check(view.camera.x != before.x,"edge scroll")
	print("MAP",view.session.scene_id," IDs ",ids," shared ",first," split ",support," redirect ",redirect," rally ",rally," final ",settled," scroll ",before," -> ",view.camera)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2,3]: quit(2);return
	if args.size()==3:
		observed = Record.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[2])))
		if observed.get("completed") != true or observed.orders.size() != 4: quit(2);return
	root.content_scale_size = Vector2i(1024,768)
	root.size = Vector2i(1024,768)
	var entry = preload("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	for path in args.slice(0,2):
		entry._load_slot(path)
		var handoff: Dictionary=entry.campaign.departure()
		entry._depart()
		if entry.screen!="sortie": printerr("Could not enter ",path);quit(1);return
		view=entry.current
		view.set_process(false)
		await process_frame
		for step in 100:
			if view.stage=="active": break
			click(Vector2(702,487))
		if not check(view.stage=="active","opening did not complete"): break
		await exercise(handoff)
		view._leave()
		await process_frame
	quit(1 if failed else 0)
