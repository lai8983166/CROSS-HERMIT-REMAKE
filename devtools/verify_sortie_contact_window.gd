extends "verify_shared_sortie_orders.gd"
## Same direct march as observe_second_chase.py, through the real viewport.

func inspect_contact(clock: int) -> void:
	var s = view.session
	var archer := view.session.find_unit(4)
	click(view.mini_point(archer.cell))
	motion(Vector2(720,400))
	view.queue_redraw()
	view.field.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var widths := []
	for id in [1207,4]:
		var actor: Dictionary = s.find_unit(id)
		var feet := Vector2i((view.field.global_position+view.field.origin+s.position(actor)).floor())
		var count := 0
		for x in range(-20,20):
			if image.get_pixelv(feet+Vector2i(x,7)).to_html(false)=="00ffff":count+=1
		var expected: int = s.cast_width(id,0) if id==4 else 0
		check(count==expected,"visible recovery at %d for %d, saw %d"%[clock,id,count])
		widths.append(count)
	var portrait := 0
	for x in range(1,49):
		if image.get_pixel(x,142).to_html(false)=="00ffff":portrait+=1
	check(portrait==s.cast_width(4,0,48),"portrait recovery at %d"%clock)
	print(clock," feet ",widths," portrait ",portrait," HP ",archer.limits.hp)
	if clock==1080:
		var enemy: Dictionary = s.find_unit(1207)
		var foot := Vector2i((view.field.global_position+view.field.origin+s.position(enemy)).floor())
		check(Rect2i(0,30,1024,570).has_point(foot),"enemy on screen")
		check(image.get_pixelv(foot+Vector2i(-20,1))!=Color.RED,"no unsolicited enemy HP bar")
		for side in 16:
			var probe := {"side":side,"instance_id":-10,"controllable":false}
			check(view.field.shows_vitals(probe)==(side in [0,4]),"single-player relation")
		view.field.selection_ids.append(1207)
		check(view.field.shows_vitals(enemy),"selected relation")
		view.field.selection_ids.erase(1207)
		check(archer.limits.hp==62 and portrait>0 and widths[1]>0 and widths[0]==0,"first hit")
		var at := Vector2i((view.field.global_position+view.field.origin+s.position(archer)).floor())
		var crop := image.get_region(Rect2i(at-Vector2i(160,100),Vector2i(320,160)))
		check(crop.save_png(OS.get_environment("CROSS_HERMIT_SAVEDATA").path_join("contact.png"))==OK,"contact crop")


func exercise(_handoff: Dictionary) -> void:
	var s = view.session
	if s.scene_id != 2:return
	var party := view.session.controlled_units()
	while s.elapsed<100:view._process(1.0/30)
	click(view.mini_point(party[0].cell))
	var bounds := Rect2()
	for unit in party:
		var hit := view.field.hit_rect(unit)
		hit.position += Common.BATTLEFIELD.position
		bounds = hit if not bounds.has_area() else bounds.merge(hit)
	drag(bounds.end,bounds.position)
	if not check(view.selected_members==[3,4,9],"selection"):return
	click(Vector2(594,667))
	var cell := Vector2i(32,118)
	click(view.mini_point(cell))
	while s.elapsed<132:view._process(1.0/30)
	click(view.field_point(cell),MOUSE_BUTTON_RIGHT)
	motion(Vector2(720,400))
	for step in 5400:
		if view.stage=="event":click(Vector2(510,336))
		if view.stage!="active":break
		view._process(1.0/30)
		if s.elapsed in [1026,1080,1112]:await inspect_contact(s.elapsed)
		if step%300==0:await process_frame
	print("stop ",s.elapsed," ",view.stage," ",party.map(func(u):return [u.cell.x,u.cell.y,u.limits.hp]))
	check(s._terminal_choice.get("script_sub")==5,"reached exit")
