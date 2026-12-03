extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var s=view.session
	var enemy:=approach_enemy()
	if not check(not enemy.is_empty(),"approach"):return
	print("target ",enemy.cell," member ",s.find_unit(4).cell)
	select_role(4)
	click(view.mini_point(enemy.cell))
	click(hit_point(enemy),MOUSE_BUTTON_RIGHT)
	var last:=""
	var releases:Array[int]=[]
	var recoveries:Array[int]=[]
	var actor:=view.session.find_unit(4)
	for i in 400:
		ticks(1)
		var phase:Dictionary=s.phases.get(4,{})
		if phase.get("stage","")=="recover" and phase.deadline-s.frame==25:
			check(s.cast_width(4,0)==20,"half recovery")
			if DisplayServer.get_name()!="headless":
				click(view.mini_point(actor.cell))
				motion(Vector2(710,400))
				view.field.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var image:=root.get_texture().get_image()
				var feet:=Vector2i((view.field.global_position+view.field.origin+s.position(actor)).floor())
				var count:=0
				for x in range(-20,20):
					if image.get_pixelv(feet+Vector2i(x,7)).to_html(false)=="00ffff":count+=1
				check(count==20,"rendered recovery width %d"%count)
		if last==phase.get("stage",""):continue
		last=phase.get("stage","")
		if last=="attack":
			check(actor.visual=="attack","bow pose")
			check(s.cast_width(4,0)==40,"full on release")
			releases.append(s.elapsed)
		elif last=="recover":
			check(actor.visual=="recover","recovery pose")
			recoveries.append(s.elapsed)
		if recoveries.size()==2:break
	if not check(recoveries.size()==2,"two consecutive bow attacks"):return
	for i in 2:check(recoveries[i]-releases[i]==12,"original bow phase 22")
	check(releases[1]-recoveries[0]==104,"100 recovery clocks and action transitions without interruption")
	print("MAP",s.scene_id," bow releases ",releases," recoveries ",recoveries)
