extends "res://verify_shared_sortie_orders.gd"
## Replay the same input recipe as the original guest observer on the formal battle screen.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or DisplayServer.get_name() == "headless":quit(2);return
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if FileAccess.get_sha256(args[0]) != recipe.save_sha256 or DirAccess.make_dir_recursive_absolute(args[2]) != OK:
		quit(2);return
	root.content_scale_size = Vector2i(1024,768)
	root.size = Vector2i(1024,768)
	var entry = preload("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	entry._load_slot(args[0])
	entry._depart()
	if entry.screen != "sortie":quit(1);return
	view = entry.current
	view.set_process(false)
	await process_frame
	for step in 100:
		if view.stage == "active":break
		click(Vector2(702,487))
	if view.stage != "active" or view.session.scene_id != int(recipe.scene):quit(1);return
	var report := {"save_sha256":recipe.save_sha256,"survey":{},"help_text":{}}
	for step in recipe.steps:
		var at := Vector2(step[2], step[3])
		if step[1] == "click":click(at)
		else:motion(at)
		view._process(1.0/30.0)
		view.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame.get_size() != Vector2i(1024,768):quit(1);return
		for region in recipe.regions:
			var r: Array = recipe.regions[region]
			var crop := frame.get_region(Rect2i(r[0],r[1],r[2],r[3]))
			if crop.save_png(args[2].path_join("%s-%s.png" % [step[0],region])) != OK:quit(1);return
		report.survey[step[0]] = view.selected_members.duplicate()
		if view.has_method("_help_lines"):
			report.help_text[step[0]] = view.call("_help_lines", view._inspected_member())
	report.completed = true
	var file := FileAccess.open(args[2].path_join("remake.json"), FileAccess.WRITE)
	if file == null:quit(1);return
	file.store_string(JSON.stringify(report))
	file.close()
	print("MAP01 sampled ", recipe.steps.size(), " HUD events")
	quit(0)
