extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var s = view.session
	var unit := view.session.find_unit(3)
	var step := Vector2i(4,0) if s.scene_id==1 else Vector2i(-4,0)
	var cell: Vector2i = unit.cell + step
	var heard: Array = []
	view.effects_audio.sound_started.connect(func(slot):heard.append(slot))
	aim(3,59)
	click(view.mini_point(unit.cell))
	click(view.field_point(cell), MOUSE_BUTTON_RIGHT)
	if not check(s.field_spell.get("skill")==59, "issued storm"):return
	var release: int = s.field_spell.release
	ticks(ceili((release-s.elapsed)/2.0))
	if not check(s.sync_effects.instances.size()==1, "target program scheduled"):return
	var event: Dictionary = s.sync_effects.instances[0]
	check(event.start-release==29 and event.offset==Vector2(step)*Vector2(32,16)+Vector2(16,8), "source signal and anchor")
	ticks(14)
	check(41 not in heard,"storm WAV before attack signal")
	ticks(1)
	check(heard.count(41)==1,"storm WAV at target animation start")
	ticks(8)
	if DisplayServer.get_name()!="headless":
		view.field.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var actual := root.get_texture().get_image()
		s.sync_effects.instances.clear()
		view.field.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var background := root.get_texture().get_image()
		var area := Rect2i(Vector2i(view.field_point(cell))-Vector2i(60,115),Vector2i(120,130))
		var changed := 0
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				if actual.get_pixel(x,y)!=background.get_pixel(x,y):changed+=1
		check(changed>0, "visible storm on commanded ground")
		print("MAP",s.scene_id," target program 3072, changed pixels ",changed)
