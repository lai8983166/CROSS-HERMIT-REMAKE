extends SceneTree
## Run from an isolated user data directory with the original DATA installation.
const School := preload("res://school_playground.tscn")
const Flow := preload("res://sim/school_postbattle_flow.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr(message)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var school := School.instantiate()
	school.auto_load = false
	school.autosave = false
	root.add_child(school)
	current_scene = school
	school._play_startup()
	check(school.cinema.visible and school.cinema.original.kind=="opening","Startup did not play the original opening")
	school.cinema.hide()
	school.find_child("open_chapter_library",true,false).pressed.emit()
	var library := school.get_node("ChapterLibrary")
	for kind in ["opening","demo","ending"]:
		var button: Button = library.find_child("watch_"+kind,true,false)
		if not button:
			check(false,"Missing movie button "+kind)
			continue
		button.pressed.emit()
		var window: AcceptDialog = library.credits_screen
		var film = window.original
		if not window.visible or not film.music.playing or film.kind != kind:
			check(false,"Original movie or soundtrack did not start: "+kind)
			continue
		var frames: int = film.frame_count
		if kind == "demo":
			var music_length: float = film.music.stream.get_length()
			check(not film.music.stream.loop and frames/60.0-music_length > 25,"Demo lost its silent tail")
			film.set_process(false)
			film.music.seek(music_length-0.15)
			await create_timer(0.5).timeout
			check(not film.music.playing,"Demo repeated its music before the film restarted")
		var spoken := 0
		var sampled := []
		for n in frames:
			film._process((n+0.01)/60.0-film.elapsed)
			if n in film.voices:
				var expected := FileAccess.get_file_as_bytes(film.source_root.path_join(film.voices[n]))
				check(film.speech.playing and film.speech.stream.data==expected,"Speech at frame "+str(n))
				spoken += 1
			if n in [170,5000,12000]:
				var visible_layers := 0
				for sprite in film.sprites:
					if sprite.visible and sprite.texture != null and sprite.self_modulate.a>0: visible_layers += 1
				check(visible_layers>0,"No rendered layers at frame "+str(n))
				sampled.append(visible_layers)
		film._process(1.0/60)
		if kind=="opening":
			film._process(0.5)
			check(window.visible and absf(film.music.volume_db+25)<1,"Opening soundtrack did not fade")
			film._process(0.5)
		if kind=="demo":
			check(window.visible and film.tick==0 and film.music.playing,"Demo failed to loop")
			window.hide()
		check(not window.visible and film.data.is_empty() and not film.music.playing and film.speech.stream==null,"End did not release "+kind)
		check(spoken==(10 if kind=="ending" else 0),"Speech count")
		print(kind," frames=",frames," layers at sampled frames=",sampled," voice events=",spoken)
	library.hide()
	if args.size()!=1:
		check(false,"Expected the settled-15-4.json checkpoint")
	else:
		var checkpoint = school.model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
		var flow := Flow.new()
		flow.bundle = checkpoint.after
		flow.phase = "post_story"
		flow._set_dated_story(Flow.SortieWeek.story(4,15))
		school.model._postbattle = flow
		check(school._act({"op":"post_skip"}) and school.model.stage()=="school_year_complete","Final week was not completed")
		check(school.cinema.visible and school.cinema.original.kind=="ending","Graduation did not launch credits")
		school.cinema.hide()
		check(not school.cinema.original.music.playing,"Skipping retained the soundtrack")
	school.queue_free()
	await process_frame
	if not failed: print("M6_CINEMA_OK")
	quit(1 if failed else 0)
