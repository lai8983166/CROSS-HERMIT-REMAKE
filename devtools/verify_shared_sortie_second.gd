extends "./verify_shared_sortie_campaign.gd"
## Second process, loading the exact title save produced by the first school return.
const Campaign := preload("res://sim/school_native_campaign.gd")

func note(action: String, fields: Dictionary) -> void:
	fields.action=action
	fields.clock=battle.session.elapsed
	audit.operations.append(fields)
	print("MAP02 ",action," ",fields.clock)

func frame(label: String) -> void:
	if not visual:return
	await create_timer(0.32).timeout
	await RenderingServer.frame_post_draw
	var pixels:=root.get_texture().get_image()
	require(pixels.get_size()==Vector2i(1024,768) and pixels.save_png(proof.path_join("second-"+label+".png"))==OK,label)

func physical(path: String) -> String:
	return ProjectSettings.globalize_path(path).replace("\\","/").simplify_path()

func load_week() -> bool:
	var first=JSON.parse_string(FileAccess.get_file_as_string(proof.path_join("new.json")))
	if not require(first is Dictionary and first.get("week2") is Dictionary and first.get("pid",0)>0 and first.pid!=OS.get_process_id(),"distinct first-process receipt"):return false
	var saved: Dictionary=first.week2
	var previous:=physical(saved.path)
	if not require(FileAccess.file_exists(previous) and previous.get_extension().to_lower()=="sav" and FileAccess.get_sha256(previous)==saved.sha256,"original player-owned week-two save"):return false
	click(313,539)
	if not await screen("load"):return false
	var entries: Array=entry.current._entries
	var row:=entries.find_custom(func(item):return physical(item.path)==previous)
	if not require(row>=0 and entries[row].date=="1年04月2週","week-two title slot"):return false
	click(283,196+row*14)
	click(400,640)
	if not await screen("school"):return false
	if not require(physical(entry.source_path)==previous and entry.school_raw.size()==198356 and entry.school_raw==Saves.native_bytes(previous) and entry.school_fields.date==[4,2] and entry.current.mission==2,"selected native bytes and second mission"):return false
	audit.original_pid=int(first.pid)
	audit.loaded={"path":previous,"sha256":saved.sha256,"bytes":entry.school_raw.size(),"score":entry.campaign.state.score}
	return require(audit.loaded.score==saved.score and entry.campaign.departure().prepared.adventure_id==2,"same campaign score and next sortie")

func controls() -> bool:
	var s=battle.session
	party=s.controlled_units()
	if not require(party.map(func(u):return u.instance_id)==[3,4,9],"deployed saved party"):return false
	click_at(battle.mini_point(party[0].cell))
	if not box_party():return false
	await frame("selection")
	if not ground(Vector2i(92,18),"initial-rally") or not advance_frames(8):return false
	if not portrait(1) or not ground(Vector2i(90,15),"split"):return false
	var start:Vector2=s.position(party[1])
	if not advance_frames(10):return false
	if not require(s.position(party[1])!=start and not party[1].path.is_empty(),"live redirect while the selected student walks"):return false
	if not ground(Vector2i(90,16),"redirect"):return false
	if not box_party() or not ground(Vector2i(90,17),"regroup") or not settle():return false
	if not portrait(0):return false
	for mode_id in [1,2]:
		click_at(Vector2(battle.SLOT_X[mode_id]+18,667))
		if not require(party[0].get("ai_strategy",2)==mode_id and s._trace.back().slice(1)==[18,3,mode_id],"individual strategy through HUD"):return false
		note("strategy",{"role":3,"mode":mode_id})
	var slot:int=party[0].input.equipped_skills.find(57)
	if not require(slot>=0,"saved barrier slot"):return false
	click_at(Vector2(battle.SLOT_X[slot]+18,626))
	click_at(battle.ATTACK_MODE.get_center())
	var at:Vector2i=party[0].cell
	click_at(battle.field_point(at),MOUSE_BUTTON_RIGHT)
	var cast: Dictionary=s.field_spell
	if not require(cast.get("caster",-1)==3 and s._trace.back().slice(1)==[8,3,at.x,at.y],"barrier ground target through HUD"):return false
	var issued:int=s.elapsed
	while s.elapsed+2<int(cast.release):
		if not advance_frames(1):return false
	var mp:int=party[0].limits.mp
	if not advance_frames(1):return false
	if not require(mp-party[0].limits.mp==15 and party[0].get("barrier_until",0)<=s.elapsed and not s.pending_wards.is_empty() and not battle.skill_modes.get(3,false),"15 MP charged on release"):return false
	note("barrier",{"role":3,"skill":57,"target":xy(at),"issued":issued,"before":mp,"after":party[0].limits.mp})
	var old:Vector2=battle.camera
	motion_to(Vector2(0,400) if old.x>0 else Vector2(1023,400))
	if not advance_frames(2) or not require(battle.camera.x!=old.x,"horizontal edge scroll"):return false
	note("edge-scroll",{"from":xy(Vector2i(old)),"to":xy(Vector2i(battle.camera))})
	motion_to(Vector2(511,310))
	var finish:int=cast.finish
	while s.elapsed<finish:
		if not advance_frames(1):return false
	if not require(party[0].get("barrier_until",0)>s.elapsed,"barrier applied after impact"):return false
	return require(s.field_spell.is_empty(),"caster recovered")

func wait_for_goal(goal: Vector2i, objective: int) -> bool:
	var s=battle.session
	for i in 4500:
		if battle.stage=="event":click(512,336)
		elif battle.stage=="active":
			var settled: bool=party.all(func(u):return u.limits.hp<=0 or u.path.is_empty())
			if settled and (objective<0 or s.find_unit(objective).side==0):
				note("waypoint",{"target":xy(goal),"cells":party.map(func(u):return xy(u.cell)),"hp":party.map(func(u):return u.limits.hp),"objective":objective})
				return true
			battle._process(0.25)
		else:break
		if i%60==0:await process_frame
	return require(false,"route to %s objective %d, stage %s, cells %s, HP %s"%[goal,objective,battle.stage,party.map(func(u):return u.cell),party.map(func(u):return u.limits.hp)])

func objectives() -> bool:
	click_at(battle.mini_point(party[0].cell))
	if not box_party():return false
	for order in [[Vector2i(34,104),-1],[Vector2i(88,125),-1]]:
		if not ground(order[0],"objective-march") or not await wait_for_goal(order[0],order[1]):return false
	var s=battle.session
	var gate: Dictionary=s.find_unit(1242)
	var at:Vector2=battle.field.hit_rect(gate).get_center()
	if not require(battle.field.pick_unit(at).get("instance_id",-1)==1242,"identified southern gate"):return false
	var before: int=s._trace.size()
	click_at(at+battle.BATTLEFIELD.position,MOUSE_BUTTON_RIGHT)
	var orders: Array=s._trace.slice(before)
	if not require(orders.map(func(row):return row.slice(1))==[[4,3,1242],[4,4,1242],[4,9,1242]],"three attack orders against southern gate: %s"%[orders]):return false
	for i in 1200:
		if gate.limits.hp<=0:break
		if battle.stage!="active":break
		battle._process(0.25)
		if i%60==0:await process_frame
	if not require(gate.limits.hp<=0,"opened southern gate, remaining HP %d"%gate.limits.hp):return false
	note("gate",{"id":1242,"hp":gate.limits.hp,"orders":orders})
	if not ground(Vector2i(80,133),"southern-objective") or not await wait_for_goal(Vector2i(80,133),1247):return false
	# A roaming defender can already have left the captured objective.
	# Only engage it if the party can see it. Keep the exit and score checks.
	var defender:Dictionary=s.find_unit(1230)
	var visible: bool=battle.field.visible_cells[defender.cell.y*s.field_width+defender.cell.x]!=0
	if defender.limits.hp>0 and not visible:
		note("defender-out-of-sight",{"id":defender.instance_id,"party":party.map(func(u):return xy(u.cell))})
	if defender.limits.hp>0 and visible:
		click_at(battle.mini_point(defender.cell))
		var aim:Vector2=battle.field.hit_rect(defender).get_center()
		if not require(battle.field.pick_unit(aim).get("instance_id",-1)==defender.instance_id,"visible southern defender"):return false
		click_at(aim+battle.BATTLEFIELD.position,MOUSE_BUTTON_RIGHT)
		for i in 600:
			if defender.limits.hp<=0 or battle.stage!="active":break
			battle._process(0.25)
			if i%60==0:await process_frame
		if not require(defender.limits.hp<=0,"cleared return path"):return false
		note("defender",{"id":defender.instance_id,"hp":defender.limits.hp})
	return ground(Vector2i(32,118),"exit")

func play() -> bool:
	click(374,57)
	if not require(entry.current.confirming,"school departure confirmation"):return false
	click(456,404)
	if not await screen("sortie"):return false
	battle=entry.current
	battle.set_process(false)
	for i in 100:
		if battle.stage!="opening":break
		click(513,337)
	if not require(battle.stage=="notice","MAP02 briefing"):return false
	click(512,336)
	if not require(battle.stage=="active" and battle.session.scene_id==2,"actual MAP02 start"):return false
	var s=battle.session
	audit.battle_instance=s.get_instance_id()
	if not await controls() or not await objectives():return false
	for i in 20000:
		match battle.stage:
			"active","consuming":battle._process(1.0)
			"event","ending":click(512,336)
			"verdict":break
			_:return require(false,"unexpected stage "+str(battle.stage))
		if i%80==0:await process_frame
	var facts:Dictionary=s.result_inputs()
	var score:Dictionary=s.native_score
	var objects:=[]
	for id in [1249,1248,1247]:
		var u:Dictionary=s.find_unit(id)
		objects.append({"id":id,"role":u.character_id,"side":u.side,"state":u.source_state,"cell":xy(u.cell)})
	if not require(battle.stage=="verdict" and s.get_instance_id()==audit.battle_instance and objects[2].side==0 and s.ending_sub==5 and facts.result_selector in [1,2,3] and party.any(func(u):return s._on_region(u,"2")) and score.supported,"genuine MAP02 objective exit and grade"):return false
	audit.result={"scene":2,"selector":facts.result_selector,"script_sub":s.ending_sub,"clock":s.elapsed,"task_grade":score.task_grade,"total_delta":score.total_delta,"total_after":score.total_after,"objectives":objects,"hp":party.map(func(u):return u.limits.hp)}
	audit.commands=s.battle_trace().commands
	if not require(score.total_after==audit.loaded.score+score.total_delta,"award from loaded score"):return false
	click(510,336)
	if not require(battle.stage=="results","MAP02 result confirmation"):return false
	await frame("results")
	click(520,727)
	if not await screen("school"):return false
	var c=entry.campaign
	var path:=physical(entry.source_path)
	if not require(entry.school_fields.date==[4,3] and entry.current.mission==3 and path.get_extension()=="chschool" and path==physical(c.save_path) and c.rounds.size()==1,"returned week-three school and saved receipt"):return false
	var state_hash:=Campaign._state_hash(c.state)
	var receipt: Dictionary=c.rounds[0]
	if not require(receipt.scene==2 and receipt.trace.commands==audit.commands and receipt.state_sha256==state_hash and c.state.score==audit.result.total_after,"saved battle and school award"):return false
	audit.returned={"date":entry.school_fields.date.duplicate(),"mission":entry.current.mission,"score":c.state.score,"path":path,"sha256":FileAccess.get_sha256(path),"state_sha256":state_hash}
	await frame("school")
	var cold:=Campaign.new()
	if not require(cold.load_progress(path) and cold.state==c.state and cold.rounds==c.rounds and cold.departure().prepared.adventure_id==3,"cold replay of production return"):return false
	audit.returned.replay_state_sha256=Campaign._state_hash(cold.state)
	return true

func _run() -> void:
	proof=OS.get_environment("APRIL_PROOF").replace("\\","/").simplify_path()
	var profile:=OS.get_user_data_dir().replace("\\","/").simplify_path()
	if OS.get_cmdline_user_args()!=PackedStringArray(["resume"]) or not proof.is_absolute_path() or not profile.to_lower().begins_with(proof.to_lower().trim_suffix("/")+"/"):
		printerr("Use the first process profile, APRIL_PROOF, and -- resume.")
		quit(2)
		return
	visual=DisplayServer.get_name()!="headless"
	if not visual:
		root.content_scale_size=Vector2i(1024,768)
		root.size=Vector2i(1024,768)
	audit={"pid":OS.get_process_id(),"renderer":DisplayServer.get_name(),"operations":[]}
	entry=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(entry)
	await process_frame
	click(502,378)
	if not await screen("title") or not await load_week() or not await play():return
	click(970,17)
	if not await screen("title"):return
	click(313,572)
	for i in 2500:
		if entry.current.confirming_exit:break
		await process_frame
	if not require(entry.current.confirming_exit,"normal title exit dialog"):return
	var output:=FileAccess.open(proof.path_join("resume.json"),FileAccess.WRITE)
	if not require(output!=null,"resume receipt open"):return
	output.store_string(JSON.stringify(audit,"\t"))
	output.close()
	click(455,390)
	await create_timer(12.0).timeout
	require(false,"title failed to exit")
