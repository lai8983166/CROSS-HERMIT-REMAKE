extends SceneTree

const School := preload("res://school_playground.tscn")
const Library := preload("res://ui/school_ybc_library.gd")

func _verify_sources(audio: Node) -> bool:
	var unique := {}
	for relative in audio.paths.values(): unique["SOUND/VOICE/" + relative] = true
	var voices := unique.size()
	var chapters: Dictionary = preload("res://sim/school_ybc_player.gd").source().chapters
	for chapter in chapters.values():
		for row in chapter.rows:
			if int(row[1]) == 63:
				var id := int(row[2])
				unique["SOUND/BGM/SE-001.MP3" if id == 34 else "SOUND/BGM/M-%03d.MP3" % id] = true
	for relative in unique:
		var stream := AudioStreamMP3.load_from_file(audio.data_root.path_join(relative))
		if stream == null or stream.get_length() <= 0:
			printerr("Missing or unreadable chapter audio: ",relative)
			return false
	print("Chapter audio sources opened: ",voices," distinct voice files, ",unique.size()-voices," music files")
	return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var school := School.instantiate()
	school.auto_load = false
	school.autosave = false
	root.add_child(school)
	school.find_child("open_chapter_library",true,false).pressed.emit()
	var library := school.get_node("ChapterLibrary") as Library
	if not _verify_sources(library.audio):
		_fail("Chapter audio catalog failed")
		return
	for i in library.chapters.item_count:
		if library.chapters.get_item_metadata(i) == "002":
			library.chapters.select(i)
	library._begin()
	if not library.audio.music.playing or not library.audio.voice.playing:
		_fail("Chapter 002 did not start original music and voice: "+library.media_status.text)
		return
	if library.audio.music.stream.data != FileAccess.get_file_as_bytes(library.audio.data_root.path_join("SOUND/BGM/M-005.MP3")):
		_fail("Wrong chapter BGM")
		return
	if library.audio.voice.stream.data != FileAccess.get_file_as_bytes(library.audio.data_root.path_join("SOUND/VOICE/V002/V002_001_01.MP3")):
		_fail("Wrong first voice")
		return
	library.controls.get_child(0).pressed.emit()
	if not library.audio.voice.playing or library.audio.voice.stream.data != FileAccess.get_file_as_bytes(library.audio.data_root.path_join("SOUND/VOICE/V002/V002_002_01.MP3")):
		_fail("Next page did not switch to the original second cue")
		return
	if not library.audio.apply_page([[63,34]]).is_empty() or not library.audio.music.playing:
		_fail("Special BGM 34 missing")
		return
	library.find_child("opening_preview",true,false).pressed.emit()
	if not library.screening.visible or not library.opening.music.playing or library.opening.layers.size() != 3:
		_fail("Original opening atlas and soundtrack did not start")
		return
	for texture in library.opening.layers:
		var image: Image = texture.get_image()
		if image == null or image.get_used_rect().size == Vector2i.ZERO:
			_fail("Decoded opening layer empty")
			return
	library.opening._process(4.6)
	if library.screening.visible or library.opening.music.playing or not library.opening.layers.is_empty():
		_fail("Opening did not finish cleanly")
		return
	library._opening()
	library.screening.hide()
	if library.opening.music.playing or not library.opening.layers.is_empty():
		_fail("Opening skip did not release resources")
		return
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fail("Expected a 1s Theora test clip and a final-week school save")
		return
	if not args.is_empty():
		library.movie_picker.file_selected.emit(args[0])
		if not library.movie.is_playing():
			_fail("Theora did not start")
			return
		await create_timer(0.35).timeout
		if not library.movie.is_playing() or library.movie.stream_position <= 0:
			_fail("Theora did not advance")
			return
		await create_timer(1.2).timeout
		if library.movie.stream != null or library.screening.visible:
			_fail("Theora did not finish")
			return
	library._begin()
	library.hide()
	if library.audio.music.playing or library.audio.voice.stream != null:
		_fail("Closing chapter left audio active")
		return
	var reader = school.story_reader
	var catalog: Dictionary = school.model.story_catalog()
	var pages: Array = school.model._story_pages
	reader.show()
	reader.show_page(pages[0],0,pages.size(),catalog,"")
	var audio = reader._audio
	var music_file: String = audio.data_root.path_join("SOUND/BGM/M-006.MP3")
	var voice_file: String = audio.data_root.path_join("SOUND/VOICE/" + str(audio.paths["16"]))
	if not audio.music.playing or not audio.voice.playing or audio.music.stream.data != FileAccess.get_file_as_bytes(music_file) or audio.voice.stream.data != FileAccess.get_file_as_bytes(voice_file):
		_fail("April Chapter016 music or speech differs from source")
		return
	var initial_voice = audio.voice.stream
	reader.show_page(pages[0],0,pages.size(),catalog,"已保存")
	if audio.voice.stream != initial_voice:
		_fail("Refreshing the save status restarted speech")
		return
	reader.show_page(pages[1],1,pages.size(),catalog,"")
	if audio.voice.stream != null or not audio.music.playing:
		_fail("April silent page did not maintain music alone")
		return
	reader.hide()
	reader.show()
	reader.show_page(pages[1],1,pages.size(),catalog,"")
	if audio.voice.stream != null or not audio.music.playing:
		_fail("Resuming mid-chapter did not restore background music")
		return
	reader.hide()
	if audio.music.playing or audio.voice.stream != null:
		_fail("Leaving the school reader left audio active")
		return
	if args.size() > 1:
		var dialog := school.get_node("CycleDialog")
		school.find_child("open_cycle",true,false).pressed.emit()
		dialog.choose.file_selected.emit(args[1])
		dialog.actions.get_child(0).pressed.emit()
		var heard_voice := false
		var heard_music := false
		for i in 300:
			if dialog.cycle.phase != "opening": break
			if dialog.audio.voice.playing: heard_voice = true
			if dialog.audio.music.playing: heard_music = true
			dialog.actions.get_child(0).pressed.emit()
		if not heard_music or not heard_voice or dialog.cycle.phase != "workroom" or dialog.audio.requested_music != dialog.cycle.raw.decode_s16(0x7a55f6-dialog.cycle.BASE) or dialog.audio.voice.playing:
			_fail("Cycle opening did not hand music to the workroom or release its last voice")
			return
		dialog.hide()
	school.queue_free()
	await process_frame
	print("M6 MEDIA PASS: Chapter002 source bytes, cue advance, track 34, opening atlas and soundtrack, skip/finish, chapter cleanup, Theora stream advancement and cycle opening")
	quit()


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
