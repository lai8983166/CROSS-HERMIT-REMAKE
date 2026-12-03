extends "verify_shared_sortie_orders.gd"
## Run in the isolated rendered guest with both school saves and a private slot directory.

func exercise(_handoff: Dictionary) -> void:
	var s = view.session
	var out := OS.get_environment("CROSS_HERMIT_SAVEDATA")
	check(view.time_budget == (-1 if s.scene_id == 1 else 72000),"mission-specific budget")
	if s.scene_id == 1:
		view.common[20].get_image().save_png(out.path_join("digits.png"))
		view.common[0].get_image().get_region(Rect2i(320,4,304,18)).save_png(out.path_join("background.png"))
	for tick in [0,1,59,60,61,3404]:
		for step in range(tick - view.field.animation_clock()):
			view._process(1.0/60.0)
			if view.stage != "active":
				check(false,"unexpected interruption")
				return
		check(view.battle_ticks() == tick,"display clock at %d"%tick)
		s.paused = true
		view._process(1.0)
		check(view.battle_ticks() == tick,"pause at %d"%tick)
		view.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var top := root.get_texture().get_image().get_region(Rect2i(320,4,304,18))
		check(top.save_png(out.path_join("clock-%d-%d.png"%[s.scene_id,tick]))==OK,"save clock")
		s.paused = false
	print("MAP",s.scene_id," clock, pause, second boundaries and 3404")
