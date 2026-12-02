extends SceneTree
## Pass the isolated APPDATA (Windows) or XDG_DATA_HOME directory after --.
const Extras := preload("res://ui/original_title_extras.gd")
const AudioOptions := preload("res://sim/original_audio_options.gd")
var failures: Array[String] = []
var exits := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func _click(position: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event, true)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if args.size() != 1 or not args[0].is_absolute_path() or not user_dir.begins_with(args[0].replace("\\", "/").simplify_path().trim_suffix("/") + "/") or FileAccess.file_exists(AudioOptions.SETTINGS):
		printerr("Set a fresh test data directory, then pass its absolute path after --")
		quit(2)
		return
	var canvas := Control.new()
	root.add_child(canvas)
	canvas.size = Vector2(1024, 768)
	var options := Extras.new()
	options.action = "option"
	options.canceled.connect(func(): exits += 1)
	canvas.add_child(options)
	await process_frame
	_check(AudioOptions.levels == PackedInt32Array([5, 5, 5]), "stock volume steps")
	_check(options._music.stream != null and options._music.playing and options._music.stream.loop, "M-003 preview")
	_click(Vector2(424, 349))
	_check(AudioOptions.levels[0] == 5, "strict left edge")
	_click(Vector2(434, 349))
	_check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioOptions.MUSIC)) == -50, "music gain")
	_click(Vector2(458, 379))
	_check(options._effects.playing, "effect preview")
	_click(Vector2(630, 408))
	_check(options._speech.playing, "voice preview")
	_click(Vector2(510, 444))
	_check(exits == 1 and FileAccess.file_exists(AudioOptions.SETTINGS), "confirm and save")
	options.free()
	AudioOptions.levels.fill(0)
	AudioOptions.apply_saved()
	_check(AudioOptions.levels == PackedInt32Array([0, 1, 9]), "reload three levels")

	var multi := Extras.new()
	multi.action = "multi"
	multi.canceled.connect(func(): exits += 1)
	canvas.add_child(multi)
	await process_frame
	_check(multi._field.text == "PlayerName " and multi._field.has_focus(), "default player name")
	multi._field.text = "測試"
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter, true)
	_check(multi._connection_page and Extras.last_player_name == "測試", "confirm edited name")
	for point in [Vector2(510, 362), Vector2(510, 395)]:
		_click(point)
		_check(multi._notice.visible, "connection feedback at " + str(point))
		multi._notice.hide()
		await process_frame
	_click(Vector2(510, 429))
	_check(exits == 2, "return to title")
	canvas.free()
	await create_timer(0.1).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AudioOptions.SETTINGS))
	if failures.is_empty():
		print("Title options and multiplayer menus passed")
	else:
		printerr(failures)
	quit(0 if failures.is_empty() else 1)
