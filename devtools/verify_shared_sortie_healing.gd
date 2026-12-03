extends "verify_shared_sortie_skills.gd"

func exercise(_handoff:Dictionary) -> void:
	var s=view.session
	var healer:=view.session.find_unit(9)
	for skill in [29,31]:
		aim(9,skill)
		click(view.mini_point(healer.cell))
		click(view.field_point(healer.cell),MOUSE_BUTTON_RIGHT)
		motion(Vector2(710,400))
		var cast:Dictionary=s.healing_spell
		if not check(cast.get("skill")==skill,"healing order"):return
		var finish:int=cast.finish
		ticks(ceili((cast.release-s.elapsed)/2.0))
		var recipients:Array=s.healing_visuals.filter(func(e):return e.skill==skill)
		if not check(recipients.any(func(e):return e.id==healer.instance_id),"self target"):return
		for event in recipients:
			var pending:Array=s.healing_impacts.filter(func(e):return e.id==event.id)
			check(pending.size()==1 and pending[0].due-event.start==(23 if skill==29 else 19),"impact signal")
		ticks(12)
		var light=view.field.light
		if DisplayServer.get_name()!="headless":
			view.field.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var key:="3032" if skill==29 else "2034"
			check(light.loaded.has(key),"recipient animation "+key)
			var image:=root.get_texture().get_image()
			var saved=s.healing_visuals.duplicate()
			s.healing_visuals.clear()
			view.field.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var plain:=root.get_texture().get_image()
			s.healing_visuals=saved
			var changed:=0
			var feet:=Vector2i(view.field_point(healer.cell))
			for x in range(-80,80):
				for y in range(-100,20):
					var p:=feet+Vector2i(x,y)
					if image.get_pixelv(p)!=plain.get_pixelv(p):changed+=1
			check(changed>0,"recipient pixels")
			print("MAP",s.scene_id," effect ",key," pixels ",changed)
		ticks(ceili((finish-s.elapsed)/2.0))
