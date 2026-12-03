extends "verify_shared_sortie_orders.gd"
## Use deployed actors and actual enemy positions. Keep the full command stream replayable.

func ticks(n: int) -> void:
	for i in n:
		if view.stage=="event":
			click(Vector2(700,480))
		if view.stage!="active": continue
		view.session.tick()
		if view.session._ending_phase!="active":view._sync()
	view._sync()

func select_role(role: int) -> void:
	var party := view.session.controlled_units()
	var slot := party.find_custom(func(u):return u.instance_id==role)
	click(view._roster_position(slot)+Vector2(24,20))

func aim(role: int, skill: int, double_slot := false) -> void:
	select_role(role)
	var member := view.session.find_unit(role)
	var slot: int=member.input.equipped_skills.find(skill)
	if not check(slot>=0,"actual loadout missing skill %d"%skill):return
	var point:=Vector2(view.SLOT_X[slot]+18,626)
	var initial_mode: bool=view.skill_modes.get(role,false)
	click(point)
	check(view.skill_modes.get(role,false)==initial_mode,"one slot click only selects the skill")
	if double_slot:
		var press:=InputEventMouseButton.new()
		press.position=root.get_final_transform()*point
		press.button_index=MOUSE_BUTTON_LEFT
		press.button_mask=MOUSE_BUTTON_MASK_LEFT
		press.pressed=true
		press.double_click=true
		root.push_input(press,false)
		button(point,MOUSE_BUTTON_LEFT,false)
	elif not view.skill_modes.get(role,false): click(view.ATTACK_MODE.get_center())
	check(view.skill_modes.get(role,false) and view.field.skill_reach==view.session.skill_reach(role,skill),"skill mode and displayed range")

func verify_release(member: Dictionary, cast: Dictionary, cost: int) -> void:
	if not check(not cast.is_empty(),"accepted skill must have a live cast"):return
	ticks((cast.release-view.session.elapsed)/2-1)
	var mp: int=member.limits.mp
	ticks(1)
	check(cast.get("released",false) and mp-member.limits.mp==cost and not view.skill_modes.get(member.instance_id,false),"release must pay %d MP once and reset skill mode, saw %d, role %d HP %d" % [cost,mp-member.limits.mp,member.instance_id,member.limits.hp])

func cast_field(role: int, skill: int, cost: int) -> void:
	var member:=view.session.find_unit(role)
	aim(role,skill,skill==57)
	click(view.mini_point(member.cell))
	var before: int=member.limits.mp
	var cell: Vector2i=member.cell
	if skill==59:cell+=Vector2i(-12,5)
	else:cell+=Vector2i(-2,0)
	click(view.field_point(cell),MOUSE_BUTTON_RIGHT)
	check(member.limits.mp==before,"no fee before release")
	var commands: Array=view.session.battle_trace().commands
	check(commands.back().slice(1)==[{57:8,59:7,29:17,31:9}[skill],role,cell.x,cell.y],"field command and target")
	var cast:Dictionary=view.session.healing_spell if skill in [29,31] else view.session.field_spell
	verify_release(member,cast,cost)
	if skill==57:
		check(member.get("barrier_until",0)<=view.session.elapsed,"barrier before impact")
		while not view.session.pending_wards.is_empty() and view.stage=="active":ticks(1)
		check(member.get("barrier_until",0)>view.session.elapsed,"barrier did not land")

func approach_enemy(role:=4, skill:=20) -> Dictionary:
	var member:=view.session.find_unit(role)
	for step in 280:
		var targets:=view.session.enemies().filter(func(e):return e.side==5 and e.source_state==1 and e.category==5 and e.limits.hp>0)
		targets.sort_custom(func(a,b):return member.cell.distance_squared_to(a.cell)<member.cell.distance_squared_to(b.cell))
		for target in targets:
			if view.session._distance(member,target)>view.session.skill_reach(role,skill):continue
			click(view.mini_point(target.cell))
			if hit_point(target)!=Vector2.INF:return target
		if targets.is_empty() or view.stage!="active" or member.limits.hp<=0:break
		if step%8!=0:
			ticks(15)
			continue
		select_role(role)
		if view.skill_modes.get(role,false):click(view.ATTACK_MODE.get_center())
		var enemy: Dictionary=targets[0]
		var point: Vector2i=enemy.cell
		click(view.mini_point(point))
		var offset:=Vector2i(signi(member.cell.x-point.x),signi(member.cell.y-point.y))
		for d in range(10,0,-1):
			var dest:=point+offset*(d/2 if offset.x!=0 and offset.y!=0 else d)
			if not view.session.walkable(dest) or not view.session.at_cell(dest).is_empty(): continue
			var p:=view.field_point(dest)
			if Rect2(55,30,969,570).has_point(p):
				click(p,MOUSE_BUTTON_RIGHT)
				break
		ticks(15)
	return {}

func hit_point(enemy: Dictionary) -> Vector2:
	var hit:=view.field.hit_rect(enemy)
	for fy in [0.5,0.25,0.75,0.05,0.95]:
		for fx in [0.5,0.25,0.75,0.05,0.95]:
			var point:=hit.position+hit.size*Vector2(fx,fy)
			if Rect2(Vector2(55,0),view.BATTLEFIELD.size-Vector2(55,0)).has_point(point) and view.field.pick_unit(point).get("instance_id",-1)==enemy.instance_id:
				return view.BATTLEFIELD.position+point
	return Vector2.INF

func exercise(handoff: Dictionary) -> void:
	cast_field(3,57,15)
	cast_field(9,29,25)
	cast_field(3,59,75)
	ticks(34)
	cast_field(9,31,30)
	if failed:return
	var enemy:=approach_enemy()
	if not check(not enemy.is_empty(),"archer could not reach a live enemy"):return
	aim(4,20)
	click(view.mini_point(enemy.cell))
	var point:=hit_point(enemy)
	if not check(view.field.pick_unit(point-view.BATTLEFIELD.position).get("instance_id",-1)==enemy.instance_id,"visible enemy hit"):return
	var archer:=view.session.find_unit(4)
	var before: int=archer.limits.mp
	click(point,MOUSE_BUTTON_RIGHT)
	if not check(before==archer.limits.mp and view.session.aimed_skills.get(4,{}).get("skill")==20,"poison arrow must start targeting before cost"):return
	verify_release(archer,view.session.aimed_skills[4],30)
	var trace:=view.session.battle_trace()
	var replay=Common.Sortie.new()
	var ok:bool=replay.open(handoff) and Record.run_trace(replay,trace).supported
	check(ok and replay.battle_trace()==trace,"independent replay with all five skills")
	for u in view.session.controlled_units():check(replay.find_unit(u.instance_id).limits==u.limits,"replayed HP/MP")
	print("MAP",view.session.scene_id," viewport casts [57,29,59,31,20], actual enemy ",enemy.instance_id," tick ",view.session.elapsed," trace ",trace.commands.size())
	replay.close()
