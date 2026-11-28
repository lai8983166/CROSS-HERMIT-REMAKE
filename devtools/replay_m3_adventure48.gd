extends SceneTree
## Rehearse the same player orders on an authenticated school save or development handoff.
const Model := preload("res://sim/school_playground.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==3 and args[0]=="--check-versions":
		_check_versions(args[1],args[2])
		return
	if args.size()==3 and args[0]=="--reload":
		_reload(args[1],args[2])
		return
	var staffed:=not args.is_empty() and args[0] in ["--staffed","--trained","--ward","--smash","--armor","--front"]
	var trained:=not args.is_empty() and args[0] in ["--trained","--ward","--smash","--armor","--front"]
	var ward:=not args.is_empty() and args[0] in ["--ward","--smash","--armor","--front"]
	var smash:=not args.is_empty() and args[0] in ["--smash","--armor","--front"]
	var armor:=not args.is_empty() and args[0] in ["--armor","--front"]
	var front:=not args.is_empty() and args[0]=="--front"
	if staffed:args.remove_at(0)
	var equipped_orders:Array=[]
	if args.size()>1 and args[0]=="--equip":
		var raw_orders=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		if not raw_orders is Array:quit(2);return
		equipped_orders=Model.Roles._integers(raw_orders)
		for order in equipped_orders:
			if not order is Dictionary or order.get("op")!="return_gear":quit(2);return
		args.remove_at(0);args.remove_at(0)
	var tape_path:=""
	if args.size()>1 and args[0]=="--trace":
		tape_path=args[1]
		args.remove_at(0);args.remove_at(0)
	var bounded:=args.size()>0 and args[0]=="--handoff"
	if bounded:
		if not equipped_orders.is_empty():quit(2);return
		args.remove_at(0)
	if args.size() not in [2,3] or FileAccess.file_exists(args[1]):quit(2);return
	var model:=Model.new()
	var session:=Sortie.new()
	if bounded:
		var handoff: Dictionary=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
		if not session.open(handoff):printerr("Development departure rejected");quit(1);return
	else:
		if not model.load_file(args[0]).supported:printerr("Cold school rejected");quit(1);return
		var commands: Array=[]
		if staffed or tape_path.is_empty():commands.append({"op":"return_move","kind":"student","member_id":3,"target_group":4,"target_slot":3})
		if trained:
			for move in [[15,-1,-1],[10,4,2],[18,-1,-1],[26,4,1]]:
				commands.append({"op":"return_move","kind":"student","member_id":move[0],"target_group":move[1],"target_slot":move[2]})
			var jobs: Array=[[2,8],[9,17],[4,16],[32,1]]
			if ward:jobs.append_array([[1,8],[14,7],[11,7],[28,7]])
			for pair in jobs:
				commands.append({"op":"return_job","member":pair[0],"job":pair[1]})
		if smash:
			for choice in [[9,31],[6,2],[16,33],[20,2],[21,33],[4,20],[10,2]]:
				commands.append({"op":"return_skill","member_id":choice[0],"skill":choice[1],"slot":0})
		if armor:
			var equipment:Array=[[20,22,0],[20,84,1],[20,9,2],[20,108,3],[6,95,0]] if front else [[5,22,0],[5,84,1],[6,9,0],[6,108,1],[6,95,2]]
			for item in equipment:
				commands.append({"op":"return_gear","member_id":item[0],"item":item[1],"slot":item[2]})
		commands.append_array(equipped_orders)
		commands.append({"op":"return_select","adventure":48})
		for i in 5:commands.append({"op":"return_mode","group":i,"teaching":false})
		commands.append({"op":"return_depart"})
		for cmd in commands:
			var changed:=model.execute(cmd)
			if not changed.supported:printerr(cmd,changed);quit(1);return
		var screen=preload("res://ui/school_playground.gd").new()
		screen.auto_load=false;screen.autosave=false
		root.add_child(screen);screen.model=model;screen.refresh()
		var play: Button=screen.postbattle_panel.find_child("play_sortie",true,false)
		if play==null or play.disabled:printerr("Missing school battle button");quit(1);return
		play.pressed.emit();session=screen.sortie_trial.session
	if not session.ready or session.scene_id!=48:quit(1);return
	var trace: Dictionary={}
	while tape_path.is_empty():
		while session._ending_phase=="opening":session.advance_opening(true)
		if not _fight(session):quit(1);return
		print("Floor ",session.scene_id," elapsed ",session.elapsed," choice ",session._terminal_choice," survivors ",session.controlled_units().filter(func(u):return u.source_state==1).size())
		if not session.can_descend():break
		var next: Sortie=session.next_floor()
		if next==null:printerr("Failed successor ",session.scene_id);quit(1);return
		session=next
	trace=session.sortie_trace() if tape_path.is_empty() else Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(tape_path)))
	if bounded:
		if not tape_path.is_empty():
			var checked:=Model.Postbattle.SortieRecord.replay(session.departure,trace)
			if not checked.supported:printerr(checked);quit(1);return
		var file:=FileAccess.open(args[1],FileAccess.WRITE)
		if file==null:quit(2);return
		file.store_string(JSON.stringify(trace));file.close()
	else:
		var before: Dictionary=model.read_postbattle().bundle
		var handoff: Dictionary=model.read_postbattle().planning.handoff
		var proof:=Model.Postbattle.SortieRecord.replay(handoff,trace)
		if not proof.supported:printerr(proof);quit(1);return
		var result:=model.execute({"op":"sortie_finish","trace":trace})
		if not result.supported:printerr(result);quit(1);return
		if args.size()==3:
			if DirAccess.make_dir_recursive_absolute(args[2])!=OK:quit(2);return
			var inputs: Dictionary={"settlement":{"before":before,"after":model.read_postbattle().bundle},"submission":{"round":handoff.prepared.rounds[0],"ratings":handoff.prepared.class_ratings,"facts":proof.facts}}
			for key in inputs:
				var path: String=args[2].path_join(key+".json")
				if FileAccess.file_exists(path):quit(2);return
				var output:=FileAccess.open(path,FileAccess.WRITE)
				if output==null:quit(2);return
				output.store_string(JSON.stringify(inputs[key]));output.close()
		for step in 15:
			var op: String={"sortie_result":"post_next","post_story":"post_skip","new_week_story":"post_skip","post_workroom":"post_school","school_entry_story":"post_skip"}.get(model.stage(),"")
			if model.stage()=="returned_school":break
			result=model.execute({"op":op})
			if not result.supported:printerr(op,result);quit(1);return
		print("January return ",model.stage()," ",model.read_postbattle().bundle.school.month,"/",model.read_postbattle().bundle.school.week)
		if model.stage()!="returned_school" or not model.save_file(args[1]).supported:quit(1);return
	quit(0)

func _fight(s: Sortie) -> bool:
	for tick in 18000:
		if s._ending_phase=="summary":return true
		if s._ending_phase=="event20":s.advance_event()
		if tick%30==0 and s._ending_phase=="active":
			var party:=s.controlled_units().filter(func(u):return u.source_state==1)
			if not party.is_empty():_orders(s,party)
		s.tick()
	printerr("Floor timed out ",s.scene_id)
	return false

func _orders(s: Sortie, party: Array) -> void:
	var fighters:=party.duplicate()
	var wounded:=party.duplicate()
	wounded.sort_custom(func(a,b):return a.limits.hp*b.limits.hp_max<b.limits.hp*a.limits.hp_max)
	if wounded[0].limits.hp*5<4*wounded[0].limits.hp_max:
		for caster in party:
			if caster.input.equipped_skills.has(31):s.cast_field_spell(caster.character_id,wounded[0].cell,31)
	var assigned:Dictionary={}
	for healer in party:
		if not s._normal_healer(healer):continue
		var previous:=s.find_unit(healer.target)
		if not previous.is_empty() and previous.side==healer.side and previous.source_state==1 and previous.limits.hp*10<9*previous.limits.hp_max:
			fighters.erase(healer);continue
		var injured:=party.filter(func(u):return u.limits.hp*5<4*u.limits.hp_max)
		injured.sort_custom(func(a,b):return a.limits.hp*b.limits.hp_max<b.limits.hp*a.limits.hp_max)
		for ally in injured:
			if ally.instance_id==healer.instance_id or s._distance(healer,ally)>24 or assigned.get(ally.instance_id,0)>=2:continue
			if healer.input.equipped_skills.has(31):s.cast_field_spell(healer.character_id,ally.cell,31)
			if healer.target==ally.instance_id or s.command_attack(healer.character_id,ally.instance_id):
				assigned[ally.instance_id]=assigned.get(ally.instance_id,0)+1
				fighters.erase(healer)
				break
	party=fighters
	if party.is_empty():return
	if s.scene_id in [51,56,61,66]:
		_corridor_orders(s,party)
		return
	var target: Dictionary={}
	for i in s.january_deep.target_count:
		var unit:=s.find_unit(1249-i)
		if not unit.is_empty() and unit.source_state==1:
			target=unit;break
	if s.scene_id in [54,59,64]:
		var guard:=s.find_unit(1232)
		if not guard.is_empty() and guard.source_state==1:target=guard
	var region: Array=s.catalog.regions["1"]
	if target.is_empty() and s.scene_id!=68:
		var goal:=Vector2i(int(region[0])%s.field_width,int(int(region[0])/s.field_width))
		var doors:=s.enemies().filter(func(u):return u.character_id in range(411,415) and u.source_state==1 and u.cell.distance_squared_to(goal)<=16)
		doors.sort_custom(func(a,b):return a.cell.distance_squared_to(goal)<b.cell.distance_squared_to(goal))
		if not doors.is_empty():target=doors[0]
	if not target.is_empty():
		for u in party:
			_guide(s,u,target.cell,target)
			if u.input.equipped_skills.has(59):s.cast_field_spell(u.character_id,target.cell,59)
			if u.input.equipped_skills.has(20):s.cast_aimed_skill(u.character_id,target.instance_id,20)
			if u.input.equipped_skills.has(11):s.cast_aimed_skill(u.character_id,target.instance_id,11)
		s.cast_aimed_skill(4,target.instance_id,20)
		s.cast_aimed_skill(5,target.instance_id,11)
	else:
		for i in party.size():
			var index: int=region[i%region.size()]
			var goal:=Vector2i(index%s.field_width,int(index/s.field_width))
			if party[i].destination!=goal and not s._on_region(party[i],"1"):_guide(s,party[i],goal,{})
	party.sort_custom(func(a,b):return a.limits.hp*b.limits.hp_max<b.limits.hp*a.limits.hp_max)
	if party[0].limits.hp*4<3*party[0].limits.hp_max:s.cast_field_spell(9,party[0].cell,31)

func _corridor_orders(s: Sortie,party: Array) -> void:
	var chief: Dictionary={}
	for i in s.january_deep.target_count:
		var candidate:=s.find_unit(1249-i)
		if not candidate.is_empty() and candidate.source_state==1:
			chief=candidate;break
	var index: int=s.catalog.regions["1"][0]
	var exit_cell:=Vector2i(index%s.field_width,int(index/s.field_width))
	var next_guard: Dictionary={}
	for cell in [[49,82],[39,87],[18,64]]:
		for actor in s.catalog.actors:
			if actor.cell!=cell:continue
			var candidate:=s.find_unit(actor.instance_id)
			if not candidate.is_empty() and candidate.source_state==1 and candidate.limits.hp>0:
				next_guard=candidate;break
		if not next_guard.is_empty():break
	for u in party:
		var goal: Dictionary=chief
		if not chief.is_empty() and u.character_id in [3,5,6,11,13,16,28,32]:goal=chief
		elif s.scene_id in [56,61,66] and not chief.is_empty():goal=chief
		elif not next_guard.is_empty():goal=next_guard
		elif s._on_region(u,"1"):continue
		elif u.character_id in [1,7,28,32,18]:goal={}
		if not goal.is_empty():
			_guide(s,u,goal.cell,goal)
			if u.input.equipped_skills.has(20):s.cast_aimed_skill(u.character_id,goal.instance_id,20)
			if u.input.equipped_skills.has(11):s.cast_aimed_skill(u.character_id,goal.instance_id,11)
			if u.input.equipped_skills.has(59):s.cast_field_spell(u.character_id,goal.cell,59)

		elif not s._on_region(u,"1") and u.destination!=exit_cell:
			_guide(s,u,exit_cell,{})
	for healer in party:
		if not healer.input.equipped_skills.has(31):continue
		var injured:=party.filter(func(u):return u.limits.hp*5<4*u.limits.hp_max)
		injured.sort_custom(func(a,b):return a.limits.hp*b.limits.hp_max<b.limits.hp*a.limits.hp_max)
		for ally in injured:
			if s.cast_field_spell(healer.character_id,ally.cell,31):break

func _guide(s: Sortie,u: Dictionary,goal: Vector2i,target: Dictionary) -> void:
	var d:Vector2i=(u.cell-goal).abs()
	if not target.is_empty() and maxi(d.x,d.y)<=u.combat.attack_range+2:
		if u.target!=target.instance_id:s.command_attack(u.character_id,target.instance_id)
		return
	if not u.path.is_empty():return
	var route:=s._paths_for(u).route(u.cell,goal,0 if target.is_empty() else 1,u.movement_type,s._route_units(u),PackedByteArray())
	if not route.is_empty():
		var next:Vector2i=route[mini(8,route.size()-1)]
		s.command_move(u.character_id,next)
	elif not target.is_empty() and u.target!=target.instance_id:s.command_attack(u.character_id,target.instance_id)


func _reload(origin: String, saved: String) -> void:
	if FileAccess.get_sha256(origin)!="1f568e05f6615d7f83a826cc90bf44e8b4f00f39cb9056df690e8eedaa9c164c":
		quit(2);return
	var start: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(origin))
	var completed: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(saved))
	if completed.get("version")!=40 or completed.commands.size()<=start.commands.size() or completed.commands.slice(0,start.commands.size())!=start.commands:
		printerr("January save does not continue the certified school");quit(1);return
	var model:=Model.new()
	if not model.load_file(saved).supported or model.stage()!="returned_school":
		printerr("January continuation rejected");quit(1);return
	var bundle: Dictionary=model.read_postbattle().bundle
	var actual: Dictionary=model.export_save()
	if [bundle.school.month,bundle.school.week]!=[14,1] or actual.state_sha256!=completed.state_sha256:
		printerr("February school state mismatch");quit(1);return
	print("Cold February school ",bundle.school.global_total_511c," state ",actual.state_sha256)
	quit(0)

func _check_versions(old_path: String,native_path: String) -> void:
	var record:=Model.Postbattle.SortieRecord
	var old: Dictionary=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(old_path)))
	var native: Dictionary=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(native_path)))
	if old.get("version")!=2 or native.get("version")!=4 or not record.valid_trace(old,[13,5],48) or not record.valid_trace(native,[13,5],48):
		printerr("Expected two valid January record formats");quit(1);return
	if record.valid_trace(native,[13,5],37) or record.valid_trace(native,[13,4],48):
		printerr("Accepted an unrelated mission or school week");quit(1);return
	var wrong:=native.duplicate(true)
	wrong.version=3
	if record.valid_trace(wrong,[13,5],48):
		printerr("Accepted mission 37's record version");quit(1);return
	wrong=native.duplicate(true)
	while wrong.floors.size()<=21:wrong.floors.append(native.floors[0])
	if record.valid_trace(wrong,[13,5],48):
		printerr("Accepted a nonexistent floor");quit(1);return
	wrong=native.duplicate(true)
	wrong.floors[0].commands[0]=[0,3,3,1000,1000]
	if record.valid_trace(wrong,[13,5],48):
		printerr("Accepted a move outside the original map");quit(1);return
	print("Both January 48 record formats and five tamper checks passed.")
	quit(0)
