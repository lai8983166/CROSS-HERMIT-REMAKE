extends SceneTree
## Exercise the LOAD screen with viewport-local input and optional guest pixel comparison.

const Menu := preload("res://ui/original_load_menu.gd")
var menu := Menu.new()
var chosen := []
var activity := []
var cancels := 0
var failures := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr(message)


func _pointer(point: Vector2, press := true) -> void:
	var move := InputEventMouseMotion.new()
	move.position = point
	root.push_input(move, true)
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = press
	root.push_input(event, true)


func _key(code: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	event.echo = echo
	root.push_input(event, true)


func _compare_guest(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "Framebuffer comparison needs a graphical guest")
		return
	var native := Image.load_from_file(path)
	if native == null or native.get_size() != Vector2i(1024, 768):
		_check(false, "Missing the 1024×768 03-empty-list.png reference")
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.get_size() != native.get_size():
		_check(false, "Framebuffer must match the original 1024×768 dimensions")
		return
	frame.convert(Image.FORMAT_RGB8)
	native.convert(Image.FORMAT_RGB8)
	var actual := frame.get_data()
	var reference := native.get_data()
	var changed := 0
	var max_channel_error := 0
	for pixel in 1024 * 768:
		var channel := 3 * pixel
		var error := maxi(absi(actual[channel] - reference[channel]),
				maxi(absi(actual[channel + 1] - reference[channel + 1]), absi(actual[channel + 2] - reference[channel + 2])))
		if error > 0:
			changed += 1
			max_channel_error = maxi(max_channel_error, error)
	print("LOAD reference differing pixels=%d max_channel_error=%d" % [changed, max_channel_error])
	_check(changed <= 2 and max_channel_error <= 8, "Original empty LOAD framebuffer differs")


func _run() -> void:
	root.size = Vector2i(1024, 768)
	root.add_child(menu)
	menu.sound_requested.connect(func(filename: String): activity.append(filename))
	menu.selected.connect(func(path: String):
		chosen.append(path)
		activity.append("load"))
	menu.canceled.connect(func():
		cancels += 1
		activity.append("cancel"))
	await process_frame
	_check(menu._sheet != null and menu._cursor != null, "Original archive and cursor load")
	_pointer(Vector2(313, 539), false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--reference="):
			await _compare_guest(arg.trim_prefix("--reference="))
	_pointer(Vector2(500, 196))
	_pointer(Vector2(388, 639))
	_key(KEY_ENTER)
	_check(chosen.is_empty() and menu._selection == -1, "Empty list rejects selection and confirmation")
	_check(activity == ["ON.WAV"], "Original disabled mouse press sounds once and stays on the page")
	var rows := []
	for i in 34:
		rows.append({"name": "檔案 %d" % i, "path": str(i), "date": "1年04月1週", "time": "2026/12/02 13:27"})
	menu.set_entries(rows)
	_pointer(Vector2(388, 639))
	_pointer(Vector2(175, 190))
	_check(menu._selection == -1 and chosen.is_empty(), "Populated page opens without selection")
	_pointer(Vector2(836, 203), false)
	_check(menu._row_at(menu._pointer) == 0 and menu._selection == -1, "Row hover through inclusive final pixel")
	_pointer(Vector2(836, 203))
	_pointer(Vector2(461, 657), false)
	_check(menu._selection == 0 and chosen.is_empty(), "Releasing LOAD does not activate it")
	_pointer(Vector2(462, 657))
	_pointer(Vector2(461, 657))
	_check(chosen == ["0"], "Only the original inclusive LOAD button accepts the press")
	_check(activity.slice(-2) == ["ON.WAV", "load"], "Confirm sound requested before the page changes")
	var previous_activity := activity.size()
	_pointer(Vector2(852, 564))
	_check(activity.size() == previous_activity + 1 and activity.back() == "ON.WAV", "Scroll plays the original select sound")
	_check(menu._first == 4 and menu._selection == 0, "Bottom scroll retains the existing selection")
	_pointer(Vector2(500, 609))
	_pointer(Vector2(388, 639))
	_check(chosen == ["0", "33"], "Last visible row loads the correct save")
	_pointer(Vector2(852, 350))
	_check(menu._first == 3, "Single-row upward scroll")
	_pointer(Vector2(852, 455))
	_check(menu._first == 4, "Single-row downward scroll")
	_pointer(Vector2(852, 236))
	_check(menu._first == 0, "Top scroll")
	_pointer(Vector2(708, 657), false)
	_pointer(Vector2(709, 657))
	_check(cancels == 0, "Release and right outside edge leave LOAD open")
	_pointer(Vector2(708, 657))
	_key(KEY_ESCAPE, true)
	_check(cancels == 1, "Inclusive cancel edge and key-repeat guard")
	_check(activity.slice(-2) == ["OFF.WAV", "cancel"], "Cancel sound requested before returning to the title")
	_key(KEY_ESCAPE)
	_check(cancels == 2, "Escape cancels")
	menu.set_entries(rows)
	_key(KEY_DOWN)
	_key(KEY_DOWN, true)
	_key(KEY_ENTER)
	_check(chosen == ["0", "33", "0"], "Explicit keyboard navigation and confirm")
	menu.queue_free()
	await process_frame
	print("Original LOAD menu checks: ", "OK" if failures.is_empty() else str(failures))
	quit(0 if failures.is_empty() else 1)
