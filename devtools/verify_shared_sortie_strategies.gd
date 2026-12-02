extends "verify_shared_sortie_orders.gd"
## Same portrait, mode buttons and source roles as the original MAP02 guest observation.

func exercise(handoff: Dictionary) -> void:
	var party := view.session.controlled_units()
	var ids := party.map(func(unit):return unit.instance_id)
	if not check(ids==[3,4,9],"fixed first- and second-week school saves"):return
	click(view._roster_position(2)+Vector2(25,20))
	if not check(view.selected_members==[9],"portrait selected student 9"):return
	var start: Array=party.map(func(u):return u.get("ai_strategy",2))
	var rendered := {}
	for mode in [0,1,2,3,3,2]:
		var previous: Array=party.map(func(u):return u.get("ai_strategy",2))
		var recorded: int=view.session.battle_trace().commands.size()
		click(Vector2([480,518,556,594][mode],667))
		var actual: Array=party.map(func(u):return u.get("ai_strategy",2))
		if not check(actual==[start[0],start[1],mode],"strategy %d observed %s"%[mode,actual]):return
		var delta: Array=view.session.battle_trace().commands.slice(recorded)
		check(delta.is_empty() if previous[2]==mode else delta.size()==1 and delta[0].slice(1)==[18,9,mode],"record only changed mode")
		if DisplayServer.get_name()!="headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var strip := root.get_texture().get_image().get_region(Rect2i(462,649,153,36)).get_data()
			if rendered.has(mode):check(rendered[mode]==strip,"same mode must render the same button row")
			else:check(not strip in rendered.values(),"different strategy must change the visible highlight")
			rendered[mode]=strip
		view.session.tick()
	drag(view._roster_position(0)+Vector2(8,5),view._roster_position(2)+Vector2(46,47))
	click(Vector2(594,667))
	check(party.all(func(u):return u.get("ai_strategy",2)==3),"group assignment")
	var trace:=view.session.battle_trace()
	var campaign = preload("res://sim/school_native_campaign.gd")
	check(campaign._valid_departure_trace(trace,handoff),"native school save admission")
	var bad := trace.duplicate(true)
	bad.commands.back()[2]=999
	check(not campaign._valid_departure_trace(bad,handoff),"reject strategy from undeployed role")
	var replay=Common.Sortie.new()
	var ok:bool=replay.open(handoff) and Record.run_trace(replay,trace).supported
	check(ok and replay.battle_trace()==trace,"fresh replay of strategy changes")
	check(replay.controlled_units().all(func(u):return u.get("ai_strategy",2)==3),"replayed per-student mode")
	print("MAP",view.session.scene_id," initial ",start," per-role modes 0,1,2,3,3,2; group ",party.map(func(u):return u.ai_strategy)," replayed ",trace.commands.filter(func(row):return row[1]==18).size()," changes")
	replay.close()
