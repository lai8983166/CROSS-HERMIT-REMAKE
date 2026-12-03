extends "verify_shared_sortie_skills.gd"

func exercise(handoff:Dictionary) -> void:
	var s=view.session
	var skill:=int(OS.get_environment("VERIFY_IMPACT_SKILL"))
	if not check(skill in [20,59],"set VERIFY_IMPACT_SKILL to 20 or 59"):return
	var role:=4 if skill==20 else 3
	if skill==59 and s.scene_id==1:
		select_role(3)
		var goal:=Vector2i(31,66)
		click(view.mini_point(goal))
		click(view.field_point(goal),MOUSE_BUTTON_RIGHT)
		ticks(600)
	var enemy:=approach_enemy(role,skill)
	if not check(not enemy.is_empty(),"approach"):return
	aim(role,skill)
	click(view.mini_point(enemy.cell))
	var at:=hit_point(enemy) if skill==20 else view.field_point(enemy.cell)
	click(at,MOUSE_BUTTON_RIGHT)
	var cast:Dictionary=s.aimed_skills.get(4,{}) if skill==20 else s.field_spell
	if not check(cast.get("skill")==skill,"HUD cast %d at %s from %s"%[skill,enemy.cell,s.find_unit(role).cell]):return
	ticks(ceili((cast.release-s.elapsed)/2.0))
	if skill == 20 and s.departure.get("arrow_impacts",false):
		var fire: int = cast.arrow_start
		if not check(fire == cast.release+34,"archer release flag 4"):return
		while s.elapsed+2 < fire:ticks(1)
		if not check(s.sync_effects.arrow_targets.is_empty(), "arrow target before actor signal"):return
		ticks(1)
		var arrows: Array = s.sync_effects.arrow_targets
		if not check(arrows.size()==1 and arrows[0].start==fire and arrows[0].due==fire and arrows[0].get("applied",false),
			"3020 flag 8 on attachment"):return
		print("MAP",s.scene_id," V102 poison arrow release/flags ",cast.release,"/",fire," ",arrows[0])
	if skill == 59 and s.departure.get("storm_impacts",false):
		if not check(s.sync_effects.storm_targets.is_empty(), "damage created before ground signal"):return
		var wave: Dictionary = s.sync_effects.instances.back()
		ticks(ceili((wave.start+9-s.elapsed)/2.0))
		var queued: Array = s.sync_effects.storm_targets.filter(func(item):return item.id==enemy.instance_id)
		if not check(queued.size()==1, "recipient at ground signal"):return
		var impact: Dictionary = queued[0]
		check(impact.start-wave.start-9 in range(10,60), "per-target wait")
		var due: int = impact.start+8
		while s.elapsed+2 < due:ticks(1)
		check(not impact.has("applied"), "damage early")
		ticks(1)
		check(impact.get("applied",false), "target signal applies damage")
	var hits:Array=s.combat_feedback.filter(func(e):return e.attack==skill and e.target==enemy.instance_id)
	if not check(hits.size()==1,"one result for target skill %d"%skill):return
	var event:Dictionary=hits[0]
	print("MAP",s.scene_id," skill ",skill," feedback ",event)
	if skill == 20 and handoff.get("arrow_impacts",false):
		var trace: Dictionary = s.battle_trace()
		var replay:=preload("res://sim/school_sortie_session.gd").new()
		var admitted: bool = replay.open(handoff) and Record.run_trace(replay,trace).supported
		check(admitted and replay.battle_trace()==trace and replay.combat_feedback==s.combat_feedback,
			"v102 independent arrow replay")
		replay.close()
		# A v101 departure uses the same source roster and the pre-signal rule.
		var old: Dictionary = handoff.duplicate(true)
		old.erase("arrow_impacts")
		var previous := trace.duplicate(true)
		previous.ticks -= int((s.elapsed-cast.release)/2)
		var old_ok: bool = replay.open(old) and Record.run_trace(replay,previous).supported
		var old_hits: Array = replay.combat_feedback.filter(func(e):return e.attack==20 and e.target==enemy.instance_id)
		check(old_ok and old_hits.size()==1 and old_hits[0].frame==replay.frame
			and old_hits[0].get("direct_skill")==20 and old_hits[0].damage==(12 if s.scene_id==1 else 3),
			"v101 independent arrow replay at release")
		print("MAP",s.scene_id," re-executed arrow commands under v101/v102 at ",previous.ticks,"/",trace.ticks)
		replay.close()
	if DisplayServer.get_name()!="headless" and event.damage>0:
		view.field.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var key:="3020" if skill==20 else "3073"
		check(view.field.light.loaded.has(key),"target clip "+key)
		var light=view.field.light
		var rendered:=root.get_texture().get_image()
		light.hide()
		await RenderingServer.frame_post_draw
		var plain:=root.get_texture().get_image()
		light.show()
		var feet:=Vector2i((view.field.global_position+view.field.origin+s.position(enemy)).floor())
		var changed:=0
		for y in range(-85,0):
			for x in range(-32,32):
				var p:=feet+Vector2i(x,y)
				if Rect2i(0,30,1024,570).has_point(p) and rendered.get_pixelv(p)!=plain.get_pixelv(p):changed+=1
		check(changed>0,"visible target effect")
