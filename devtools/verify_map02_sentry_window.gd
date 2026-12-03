extends "verify_shared_sortie_orders.gd"
## Pass returned.sav. The digest comes from verify_map02_sentry_draws.py.
const EXPECTED := "9a546184170d6e7513796d6145c2fa58310a460e51e1b76bebfc25aeee76344c"
const Sentry:=preload("res://ui/sortie_sentry.gd")

func verify_tracks(u: Dictionary) -> void:
	var skin: Dictionary=view.session.catalog.skins[u.skin_key]
	var renderer=view.field.sentry
	if not check(renderer.load_archive(skin),"50E source"):return
	var pixels:={}
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for action in [1,2,7,15,24]:
		for direction in [1,2,3,4,6,7,8,9]:
			var sample:={"sentry_action":action,"sentry_started":100,"facing":["","SW","S","SE","W","","E","NW","N","NE"][direction]}
			var events: Array=Sentry.track(sample).events
			for age in range(41 if action==7 else 384):
				var sounds:=events.filter(func(e):return e[0]==age).map(func(e):return e[1])
				var layers:=[]
				for row in Sentry.layers(sample,100+age):
					var frame: int=row[0]
					if not pixels.has(frame):
						var image:=Sentry.Images.image(renderer.archive,frame,skin.palette_variant)
						var sha:=HashingContext.new()
						sha.start(HashingContext.HASH_SHA256)
						sha.update(image.get_data())
						pixels[frame]=sha.finish().hex_encode()
					layers.append(row+[pixels[frame]])
				digest.update((JSON.stringify([action,direction,age,sounds,layers])+"\n").to_utf8_buffer())
	var actual:=digest.finish().hex_encode()
	print("50E draw and sound digest ",actual)
	check(actual==EXPECTED,"Original draws, palettes and audio")

func compare_window(u: Dictionary) -> void:
	var field:=view.field
	click(view.mini_point(u.cell))
	motion(Vector2(710,400))
	view._sync()
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not check(u in field.paint_units,"Guard on screen"):return
	var host:=field.actors.get_child(field.paint_units.find(u))
	if not check(host.has_meta("sentry"),"Guard layer"):return
	var group: Node2D=host.get_meta("sentry")
	check(group.visible and group.get_child_count()==3,"Body and both light layers")
	var foot:=Vector2i((field.global_position+field.origin+view.session.position(u)).floor())
	var area:=Rect2i(foot-Vector2i(80,100),Vector2i(160,128))
	var actual:=root.get_texture().get_image().get_region(area)
	group.hide()
	host.queue_redraw()
	await RenderingServer.frame_post_draw
	var old:=root.get_texture().get_image().get_region(area)
	var changed:=0
	for y in area.size.y:
		for x in area.size.x:
			if actual.get_pixel(x,y)!=old.get_pixel(x,y):changed+=1
	check(changed>100,"Visible change from legacy standing frame")
	print("Sentry attack changed pixels ",changed)
	field.queue_redraw()

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:quit(2);return
	root.content_scale_size=Vector2i(1024,768)
	root.size=Vector2i(1024,768)
	var entry=preload("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	entry._load_slot(args[0])
	entry.campaign.save_version=108
	entry._depart()
	if entry.screen!="sortie":quit(1);return
	view=entry.current
	view.set_process(false)
	await process_frame
	for step in 100:
		if view.stage=="active":break
		click(Vector2(702,487))
	var s=view.session
	if not check(view.stage=="active" and s.scene_id==2,"Open MAP02"):quit(1);return
	var u: Dictionary=s.find_unit(1204)
	verify_tracks(u)
	var cues: Array=[]
	view.effects_audio.sound_started.connect(func(slot):
		if slot==76:cues.append(s.elapsed))
	for clock in range(2,1975,2):
		if clock==124:
			for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"March")
		s.tick()
		if clock==246:check(u.sentry_action==24 and u.sentry_started==246,"Long idle")
		if clock==1690:check(u.sentry_action==1 and u.sentry_started==1689,"Resume idle")
		if clock==1792:
			check(u.sentry_action==7 and u.sentry_started==1780 and Sentry.layers(u,clock).size()==3,"Release")
			if DisplayServer.get_name()!="headless":await compare_window(u)
		if clock==1822:check(u.sentry_action==15 and u.sentry_started==1821,"Recovery")
		if clock==1972:check(u.sentry_action==2 and u.sentry_started==1971,"Return")
	print("WAV 76 at ",cues)
	check(cues==[246],"One idle sound despite the picture loop")
	view._leave()
	await process_frame
	quit(1 if failed else 0)
