extends "verify_shared_sortie_skills.gd"

func verify_recovery_pixels(actor: Dictionary, reference_age: int) -> void:
	var field := view.field
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var index := field.paint_units.find(actor)
	if not check(index >= 0,"bow recovery is visible"): return
	var layer := field.actors.get_child(index) as Node2D
	var foot: Vector2 = field.origin + view.session.position(actor)
	var area := Rect2i(Vector2i((field.global_position + foot).floor()) - Vector2i(48,80),Vector2i(96,84))
	var drawn := root.get_texture().get_image().get_region(area)
	var actual := field._draw_actor.bind(layer,index)
	layer.draw.disconnect(actual)
	layer.queue_redraw()
	await RenderingServer.frame_post_draw
	var background := root.get_texture().get_image().get_region(area)
	# Substitute the same pose in the middle of the source's final six-clock step.
	var reference := field.draw_unit_pose.bind(layer,actor,foot,"basic_recover",actor.facing,reference_age)
	layer.draw.connect(reference)
	layer.queue_redraw()
	await RenderingServer.frame_post_draw
	var expected := root.get_texture().get_image().get_region(area)
	layer.draw.disconnect(reference)
	layer.draw.connect(actual)
	layer.queue_redraw()
	var changed := 0
	for y in area.size.y:
		for x in area.size.x:
			if expected.get_pixel(x,y) != background.get_pixel(x,y): changed += 1
	check(changed > 100 and drawn.get_data() == expected.get_data(),"held bow pixels, visible body %d"%changed)
	print("MAP",view.session.scene_id," held bow body ",changed," visible pixels, facing ",actor.facing)


func verify_recovery_clock(actor: Dictionary) -> void:
	var field := view.field
	var skin: Dictionary = view.session.catalog.skins[actor.skin_key]
	var pose: Dictionary = skin.actions.basic_recover[field.pose_slot(actor,actor.facing)]
	click(view.mini_point(actor.cell))
	motion(Vector2(710,400))
	for age in 89:
		var current: int = field.animation_clock() - actor.visual_started_frame * 2
		if not check(current == age and actor.visual == "recover","continuous recovery clock %d / %d"%[age,current]): return
		# 46B760 updates the actor on the same world tick as phase 23 begins.
		var index := mini((age+1)/6,5)
		var actual := field.pose_step(pose,"basic_recover",current)
		if not check(actual.index == index,"source recovery step %d at clock %d"%[index,age]): return
		if age == 38 and DisplayServer.get_name() != "headless":
			await verify_recovery_pixels(actor,32)
		if age < 88: view._process(1.0/60.0)
	print("MAP",view.session.scene_id," bow recovery 0..88, facing ",actor.facing," final sprite ",pose.steps[5].layers[0].frame)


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
			if recoveries.size()==2: await verify_recovery_clock(actor)
		if recoveries.size()==2:break
	if not check(recoveries.size()==2,"two consecutive bow attacks"):return
	for i in 2:check(recoveries[i]-releases[i]==12,"original bow phase 22")
	check(releases[1]-recoveries[0]==104,"100 recovery clocks and action transitions without interruption")
	print("MAP",s.scene_id," bow releases ",releases," recoveries ",recoveries)
