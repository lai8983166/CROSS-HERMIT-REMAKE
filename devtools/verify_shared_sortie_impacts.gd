extends "verify_shared_sortie_skills.gd"

func exercise(_handoff:Dictionary) -> void:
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
	var hits:Array=s.combat_feedback.filter(func(e):return e.attack==skill and e.target==enemy.instance_id)
	if not check(hits.size()==1,"one result for target skill %d"%skill):return
	var event:Dictionary=hits[0]
	print("MAP",s.scene_id," skill ",skill," feedback ",event)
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
