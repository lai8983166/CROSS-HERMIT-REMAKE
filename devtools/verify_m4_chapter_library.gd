extends SceneTree
const School := preload("res://school_playground.tscn")
const Library := preload("res://ui/school_ybc_library.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not FileAccess.file_exists(args[0]):
		printerr("Expected an original school save path")
		quit(1)
		return
	var school := School.instantiate()
	school.auto_load = false
	school.autosave = false
	root.add_child(school)
	var button := school.find_child("open_chapter_library",true,false) as Button
	var library := school.get_node_or_null("ChapterLibrary") as Library
	if button == null or library == null or library.chapters.item_count != 153:
		printerr("Missing school chapter selector")
		quit(1)
		return
	button.pressed.emit()
	for i in library.chapters.item_count:
		if library.chapters.get_item_metadata(i) == "310":
			library.chapters.select(i)
	library.find_child("import_school_save",true,false).pressed.emit()
	if not library.visible or not library.save_picker.visible:
		printerr("Save picker did not open")
		quit(1)
		return
	library.save_picker.hide()
	library.save_picker.file_selected.emit(args[0])
	if library.initial.get("source_sha256") != FileAccess.get_sha256(args[0]):
		printerr("Selected save was not imported")
		quit(1)
		return
	var choices := []
	for step in 500:
		if library.player.status == "end":
			break
		if library.player.status not in ["menu","page"]:
			printerr("Unexpected reader status ",library.player.status)
			quit(1)
			return
		var pick := 1 if library.player.status == "menu" else 0
		var control := library.controls.get_child(pick) as Button
		if pick == 1:
			choices.append(control.text)
		control.pressed.emit()
	var expected := ["２這就是你們所選擇的道路嗎？","２那麼，\n　就請那擁有堅強意志的人加入我們吧。"]
	var ok := library.player.status == "end" and choices == expected
	print("Chapter310 school UI save import and choices ",choices)
	quit(0 if ok else 1)
