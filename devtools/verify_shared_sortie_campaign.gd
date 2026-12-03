extends "./verify_player_april.gd"
## One player-owned MAP01, from New Game to the next school's native save and title exit.
var battle
var party: Array

func frame(label: String) -> void:
	if visual and label in ["party-selection","results"]:await super.frame(label)

func _run() -> void:
	if OS.get_cmdline_user_args()!=PackedStringArray(["new"]):
		printerr("Pass new for the first continuous campaign run.")
		quit(2)
		return
	if DisplayServer.get_name()=="headless":
		root.content_scale_size=Vector2i(1024,768)
		root.size=Vector2i(1024,768)
	await super._run()

func save_week(week: int) -> bool:
	var state:=school_state()
	var expected_grade:int=5 if week==1 else audit.result.task_grade
	var expected_score:int=0 if week==1 else audit.result.total_after
	if not require(state.date==[4,week] and state.students==[3,4,9] and state.teachers==[101] and state.group==[3,4,9,-1] and state.mission==week,"school roster and mission"):return false
	if not require([state.grade1,state.open,state.music,state.score,state.background]==[expected_grade,[1,0] if week==1 else [1,1],11 if week==1 else 9,expected_score,6 if week==1 else 8],"weekly award and world state"):return false
	click(132,17)
	if not await screen("save") or not require(Saves.entries().size()==week-1,"explicit player slots"):return false
	click(293,257)
	if not require(entry.screen=="save" and Saves.entries().size()==week,"save slot written"):return false
	state.path=ProjectSettings.globalize_path(entry.source_path).replace("\\","/")
	var raw:=Saves.native_bytes(state.path)
	if not require(raw.size()==198356 and raw==entry.school_raw,"production save must match the live school image"):return false
	state.sha256=FileAccess.get_sha256(state.path)
	state.bytes=raw.size()
	audit["week%d"%week]=state
	if week==1 and not require(state.sha256=="f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96","new-game departure identity"):return false
	click(731,258)
	return await screen("school")

func note(action: String, fields: Dictionary) -> void:
	fields.action=action
	fields.clock=battle.session.elapsed
	audit.operations.append(fields)
	print("MAP01 ",action," ",fields.clock)

func xy(p: Vector2i) -> Array:
	return [p.x,p.y]

func click_at(p: Vector2, which:=MOUSE_BUTTON_LEFT) -> void:
	click(roundi(p.x),roundi(p.y),which)

func motion_to(p: Vector2, mask:=0) -> void:
	var event:=InputEventMouseMotion.new()
	event.position=root.get_final_transform()*p
	event.button_mask=mask
	root.push_input(event,false)

func left_down(p: Vector2, down: bool) -> void:
	var event:=InputEventMouseButton.new()
	event.position=root.get_final_transform()*p
	event.button_index=MOUSE_BUTTON_LEFT
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed=down
	root.push_input(event,false)

func box_party() -> bool:
	var bounds:=Rect2()
	for u in party:
		var r:Rect2=battle.field.hit_rect(u)
		r.position+=battle.BATTLEFIELD.position
		bounds=r if not bounds.has_area() else bounds.merge(r)
	var a:=bounds.position-Vector2(3,3)
	var b:=bounds.end+Vector2(3,3)
	motion_to(a)
	left_down(a,true)
	motion_to(b,MOUSE_BUTTON_MASK_LEFT)
	if not require(battle.selecting and battle._selection_rect().has_area(),"visible drag rectangle"):return false
	left_down(b,false)
	if not require(battle.selected_members==[3,4,9] and battle.field.selection_ids==battle.selected_members,"box selected all three field sprites"):return false
	note("box",{"from":xy(Vector2i(a)),"to":xy(Vector2i(b)),"selected":battle.selected_members.duplicate()})
	return true

func portrait(index: int) -> bool:
	click_at(battle._roster_position(index)+Vector2(24,20))
	return require(battle.selected_members==[party[index].instance_id],"roster selects one member")

func ground(goal: Vector2i, label: String) -> bool:
	var s=battle.session
	var ids:Array=battle.selected_members.duplicate()
	var point:Vector2=battle.field_point(goal)
	if not Rect2(55,38,957,555).has_point(point):
		click_at(battle.mini_point(goal))
		point=battle.field_point(goal)
	if not require(battle.BATTLEFIELD.has_point(point),"destination on map"):return false
	var before:int=s._trace.size()
	var unchanged:={}
	for u in party:
		if u.instance_id not in ids:unchanged[u.instance_id]=[u.cell,u.destination,u.path.duplicate()]
	click_at(point,MOUSE_BUTTON_RIGHT)
	var rows:Array=s._trace.slice(before)
	var owners:=rows.map(func(r):return r[2] if r.size()>=5 and r[1]==3 and r.slice(3,5)==xy(goal) else -1)
	if not require(owners==ids,"%s %s at %s; camera %s selected %s hit %d trace %s caster %d"%[
		label,goal,point,battle.camera,ids,battle.field.pick_unit(point-battle.BATTLEFIELD.position).get("instance_id",-1),rows,s.field_spell.get("caster",-1)]):return false
	for u in party:
		if unchanged.has(u.instance_id) and not require(unchanged[u.instance_id]==[u.cell,u.destination,u.path],"unselected unit retasked"):return false
	note(label,{"selected":ids,"target":xy(goal),"trace_rows":rows})
	return true

func advance_frames(count: int) -> bool:
	for i in count:
		while battle.stage=="event":click(512,336)
		if not require(battle.stage=="active","active field during controls"):return false
		battle._process(1.0/float(battle.session.catalog.interaction.logic_hz))
	return true

func settle() -> bool:
	for i in 1200:
		if party.all(func(u):return u.path.is_empty()):break
		if not advance_frames(1):return false
	var cells:=party.map(func(u):return xy(u.cell))
	if not require(party.all(func(u):return u.path.is_empty()) and cells[0]!=cells[1] and cells[1]!=cells[2] and cells[2]!=cells[0],"three independently settled units"):return false
	note("settled",{"cells":cells})
	return true

func controls() -> bool:
	var s=battle.session
	party=s.controlled_units()
	if not require(party.map(func(u):return u.instance_id)==[3,4,9],"deployed first-week party"):return false
	if not box_party():return false
	await frame("party-selection")
	if not ground(Vector2i(31,22),"initial-rally") or not settle():return false
	if not portrait(0) or not ground(Vector2i(29,24),"split"):return false
	var start:Vector2=s.position(party[0])
	if not advance_frames(12):return false
	if not require(s.position(party[0])!=start and not party[0].path.is_empty(),"member moving at redirect"):return false
	if not ground(Vector2i(33,22),"redirect"):return false
	click_at(battle.mini_point(Vector2i(31,22)))
	if not box_party() or not ground(Vector2i(32,19),"regroup") or not settle():return false
	if not portrait(0):return false
	for mode_id in [1,2]:
		click_at(Vector2(battle.SLOT_X[mode_id]+18,667))
		if not require(party[0].get("ai_strategy",2)==mode_id and s._trace.back().slice(1)==[18,3,mode_id],"strategy release through HUD"):return false
		note("strategy",{"role":3,"mode":mode_id})
	var slot:int=party[0].input.equipped_skills.find(57)
	if not require(slot>=0,"barrier equipped on selected student"):return false
	click_at(Vector2(battle.SLOT_X[slot]+18,626))
	click_at(battle.ATTACK_MODE.get_center())
	if not require(battle.skill_modes.get(3,false),"field casting mode"):return false
	var at:Vector2i=party[0].cell
	click_at(battle.field_point(at),MOUSE_BUTTON_RIGHT)
	var cast:Dictionary=s.field_spell
	if not require(cast.get("caster",-1)==3 and s._trace.back().slice(1)==[8,3,at.x,at.y],"barrier accepted on own cell"):return false
	var issued:int=s.elapsed
	while s.elapsed+2<int(cast.release):
		if not advance_frames(1):return false
	var before:int=party[0].limits.mp
	if not advance_frames(1):return false
	if not require(before-party[0].limits.mp==15 and party[0].get("barrier_until",0)<=s.elapsed and not s.pending_wards.is_empty() and not battle.skill_modes.get(3,false),"barrier release and 15 MP fee"):return false
	note("barrier",{"role":3,"skill":57,"target":xy(at),"issued":issued,"before":before,"after":party[0].limits.mp})
	var old:Vector2=battle.camera
	var edge:=Vector2(1023,400) if old.x<battle.session.field_width*32-1024 else Vector2(0,400)
	motion_to(edge)
	if not advance_frames(2) or not require(battle.camera.x!=old.x,"edge scroll from %s at %s with pointer %s and held buttons %d"%[old,edge,battle.pointer,battle.held_buttons]):return false
	note("edge-scroll",{"from":xy(Vector2i(old)),"to":xy(Vector2i(battle.camera))})
	motion_to(Vector2(511,310))
	# The slot stops accepting movement until the original post-release animation completes.
	var finish:int=cast.finish
	while s.elapsed<finish:
		if not advance_frames(1):return false
	if not require(party[0].get("barrier_until",0)>s.elapsed,"barrier applied after impact"):return false
	if not require(s.field_spell.is_empty(),"barrier recovery completed"):return false
	for row in [[0,Vector2i(15,38)],[1,Vector2i(47,38)],[2,Vector2i(31,27)]]:
		if not portrait(row[0]) or not ground(row[1],"defend"):return false
	return true

func new_game() -> bool:
	if not require(Saves.entries().is_empty(),"empty title profile"):return false
	audit.operations=[]
	click(313,505)
	if not await screen("story") or not await story("workroom"):return false
	click(917,741)
	if not await story("school") or not await save_week(1):return false
	click(374,57)
	if not require(entry.current.confirming,"departure confirmation"):return false
	click(456,404)
	if not await screen("sortie"):return false
	battle=entry.current
	battle.set_process(false)
	for i in 100:
		if battle.stage!="opening":break
		click(513,337)
	if not require(battle.stage=="notice","MAP01 briefing"):return false
	click(512,336)
	if not require(battle.stage=="active" and battle.session.scene_id==1,"MAP01 start"):return false
	audit.battle_instance=battle.session.get_instance_id()
	if not await controls():return false
	for i in 20000:
		match battle.stage:
			"active","consuming":battle._process(1.0)
			"event","ending":click(512,336)
			"verdict":break
			_:return require(false,"unexpected battle stage "+str(battle.stage))
		if i%100==0:await process_frame
	if not require(battle.stage=="verdict" and battle.session.get_instance_id()==audit.battle_instance,"same battle reached verdict"):return false
	var facts:Dictionary=battle.session.result_inputs()
	var score:Dictionary=battle.session.native_score
	if not require(facts.result_selector==1 and score.supported and score.total_delta>0 and score.total_after==audit.week1.score+score.total_delta,"genuine defence victory and computed score"):return false
	audit.result={"selector":facts.result_selector,"clock":battle.session.elapsed,"task_grade":score.task_grade,"total_delta":score.total_delta,"total_after":score.total_after}
	audit.commands=battle.session.battle_trace().commands
	click(510,336)
	if not require(battle.stage=="results","results screen"):return false
	await frame("results")
	click(520,727)
	if not await screen("growth"):return false
	var award:Dictionary=entry.current.after.last_result
	if not require(award.scene==1 and award.experience==score.total_delta,"growth from this battle"):return false
	audit.award={"scene":award.scene,"grade":award.grade,"experience":award.experience,"mvp":award.mvp}
	while entry.current.page<0:await process_frame
	for i in entry.current.pages.size():key(KEY_SPACE)
	click(871,746)
	if not await screen("story") or not await story("workroom"):return false
	click(917,741)
	if not await story("school"):return false
	if not require(audit.pages=={"003":153,"004":16,"005":9,"006":141,"007":43,"008":73,"009":13},"seven original campaign scripts"):return false
	if not await save_week(2):return false
	audit.next_mission=entry.current.mission
	return require(audit.next_mission==audit.week2.mission and audit.next_mission==2,"next school task from the returned save")
