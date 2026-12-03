extends "verify_shared_sortie_skills.gd"

func check_field_directions() -> void:
	var bytes := PackedByteArray()
	var keypad := {"SW":1,"S":2,"SE":3,"W":4,"E":6,"NW":7,"N":8,"NE":9}
	for y in range(-32,33):
		for x in range(-32,33):
			bytes.append(keypad[Common.Sortie.ground_cast_facing(Vector2i(x,y))])
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	check(digest.finish().hex_encode()=="ed492c663a793007b24a12fb25477d68bf6c7137bafc219bea949f073dc030de","4225 native field-target directions")


func check_actor_pixels(unit: Dictionary, before: String) -> void:
	var field := view.field
	var facing: String = unit.field_cast_facing
	var foot: Vector2 = field.global_position + field.origin + view.session.position(unit)
	var crop := Rect2i(Vector2i(foot.floor())-Vector2i(48,80),Vector2i(96,84))
	field.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var aimed := root.get_texture().get_image().get_region(crop)
	unit.field_cast_facing = before
	field.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var standing := root.get_texture().get_image().get_region(crop)
	unit.field_cast_facing = facing
	field.queue_redraw()
	var changed := 0
	for y in crop.size.y:
		for x in crop.size.x:
			if aimed.get_pixel(x,y) != standing.get_pixel(x,y): changed += 1
	check(changed > 100,"turning the caster changes the body")
	print("MAP",view.session.scene_id," ",unit.visual," ",before," -> ",facing," changed ",changed," pixels")


func exercise(_handoff: Dictionary) -> void:
	var s = view.session
	check_field_directions()
	var unit := view.session.find_unit(3)
	var step := Vector2i(4,0) if s.scene_id==1 else Vector2i(-4,0)
	var cell: Vector2i = unit.cell + step
	var before: String = unit.facing
	var expected := "E" if step.x > 0 else "W"
	var heard: Array = []
	view.effects_audio.sound_started.connect(func(slot):heard.append(slot))
	aim(3,59)
	click(view.mini_point(unit.cell))
	click(view.field_point(cell), MOUSE_BUTTON_RIGHT)
	if not check(s.field_spell.get("skill")==59, "issued storm"):return
	var facing: String = unit.get("field_cast_facing",unit.facing)
	check(facing == expected,"storm preparation faces %s, saw %s (standing %s)"%[expected,facing,before])
	if DisplayServer.get_name() != "headless": await check_actor_pixels(unit,before)
	var release: int = s.field_spell.release
	ticks(ceili((release-s.elapsed)/2.0))
	check(unit.get("field_cast_facing",unit.facing) == expected,"storm release faces commanded ground")
	if DisplayServer.get_name() != "headless": await check_actor_pixels(unit,before)
	print("MAP",s.scene_id," storm caster ",before," -> ",expected," during preparation and release")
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
