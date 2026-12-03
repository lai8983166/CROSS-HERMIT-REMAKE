extends "verify_shared_sortie_orders.gd"

func capture(label: String) -> void:
	motion(Vector2(720,400))
	view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image().get_region(Rect2i(0,30,100,171))
	check(image.save_png(OS.get_environment("CROSS_HERMIT_SAVEDATA").path_join(label+".png"))==OK,"save portrait crop")


func exercise(_handoff: Dictionary) -> void:
	if view.session.scene_id != 2: return
	var party := view.session.controlled_units()
	await capture("idle")
	click(Vector2(26,56))
	check(view.selected_members == [3],"single portrait")
	await capture("selected")
	click(view.mini_point(party[0].cell))
	var bounds := Rect2()
	for unit in party:
		var hit := view.field.hit_rect(unit)
		hit.position += Common.BATTLEFIELD.position
		bounds = hit if not bounds.has_area() else bounds.merge(hit)
	drag(bounds.end,bounds.position)
	check(view.selected_members == [3,4,9],"group")
	await capture("group")
	# Exercise the two inactive colors on the same portrait, independently
	# of whether the simulation takes the native path into that encounter.
	party[0].source_state=3
	party[1].source_state=4
	await capture("inactive")
	var seats := view.result_slots.duplicate()
	check(view._roster_group(3)==0,"actual departure seats")
	view.result_slots[seats.find(3)]=-1
	view.result_slots[9]=3
	check(view._roster_group(3)==2,"group follows school seats including holes")
	view.result_slots=seats
