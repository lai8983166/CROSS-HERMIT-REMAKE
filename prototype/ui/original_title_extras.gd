extends Control
## Original title Option screen and the player-name/connection-type pages of NetTask.
signal canceled
const Atlas := preload("res://ui/original_ui_atlas.gd")
const AudioOptions := preload("res://sim/original_audio_options.gd")
const CANVAS := Vector2(1024, 768)
const OPTION_ORIGIN := Vector2(312, 299)
const NAME_ORIGIN := Vector2(377, 331)
const CONNECTION_ORIGIN := Vector2(366, 313)
const OPTION_OK := Rect2i(406, 432, 211, 26)
const NAME_HITS := [Rect2i(407, 401, 96, 25), Rect2i(520, 401, 95, 25)]
const CONNECTION_HITS := [Rect2i(384, 349, 255, 28), Rect2i(384, 382, 255, 28), Rect2i(384, 415, 255, 28)]
const NAME_PRESSED := [Rect2i(0, 108, 136, 29), Rect2i(136, 108, 134, 29)]
const CONNECTION_PRESSED := [Rect2i(0, 142, 293, 35), Rect2i(0, 177, 293, 33), Rect2i(0, 210, 293, 35)]
const DEFAULT_NAME := "PlayerName "

var action := ""
var data_root := ""
static var last_player_name := DEFAULT_NAME
var _connection_page := false
var _textures := {}
var _pointer := Vector2(-1, -1)
var _left_held := false
var _music := AudioStreamPlayer.new()
var _effects := AudioStreamPlayer.new()
var _speech := AudioStreamPlayer.new()
var _field: LineEdit
var _field_layer: Control
var _default_glyphs: Texture2D
var _notice := AcceptDialog.new()
var _return_after_notice := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	if data_root.is_empty():
		data_root = OS.get_environment("CROSS_HERMIT_DATA")
	if data_root.is_empty():
		data_root = ProjectSettings.globalize_path("res://").path_join("../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	var name_of_bundle := "TACTICS/OPTION.BIN" if action == "option" else "TACTICS/NETDATA.BIN"
	var ids := [0, 1, 2] if action == "option" else [0, 1, 2, 7]
	var images := Atlas.load_images(data_root.path_join(name_of_bundle), ids)
	if images.has(7):
		# 0x44C9A0 draws black at alpha 160 over the right nine columns.
		# Apply the original D3D blend rounding once, independent of the GPU backend.
		var image: Image = images[7]
		var strip := image.get_region(Rect2i(1015, 0, 9, 768))
		var pixels := strip.get_data()
		for i in range(0, pixels.size(), 4):
			for channel in 3:
				@warning_ignore("integer_division")
				pixels[i + channel] = (pixels[i + channel] * 95 + 127) / 255
		strip.set_data(9, 768, false, Image.FORMAT_RGBA8, pixels)
		image.blit_rect(strip, Rect2i(0, 0, 9, 768), Vector2i(1015, 0))
	for id in images:
		_textures[id] = ImageTexture.create_from_image(images[id])
	if not _textures.is_empty():
		Atlas.use_software_cursor(self)
	AudioOptions.apply_saved(data_root)
	for player: AudioStreamPlayer in [_music, _effects, _speech]:
		add_child(player)
	AudioOptions.route(_music, AudioOptions.MUSIC)
	AudioOptions.route(_effects, AudioOptions.SFX)
	AudioOptions.route(_speech, AudioOptions.VOICE)
	if action == "option":
		var path := data_root.path_join("SOUND/BGM/M-003.MP3")
		if FileAccess.file_exists(path):
			var track := AudioStreamMP3.load_from_file(path)
			if track != null:
				track.loop = true
				_music.stream = track
				_music.play()
	else:
		_build_name_field()
	add_child(_notice)
	_notice.ok_button_text = "返回"
	_notice.visibility_changed.connect(func():
		if not _notice.visible:
			if _return_after_notice:
				canceled.emit()
			else:
				grab_focus())
	mouse_entered.connect(func(): _move_pointer(get_local_mouse_position()))
	mouse_exited.connect(func(): _pointer = Vector2(-1, -1); _left_held = false; queue_redraw())
	resized.connect(_fit)
	_fit()
	_move_pointer(get_local_mouse_position())
	if action == "option":
		grab_focus()


func _exit_tree() -> void:
	for player: AudioStreamPlayer in [_music, _effects, _speech]:
		player.stop()
		player.stream = null


func _build_name_field() -> void:
	_field_layer = Control.new()
	_field = LineEdit.new()
	add_child(_field_layer)
	_field_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field_layer.size = CANVAS
	_field_layer.add_child(_field)
	_field.position = Vector2(445, 366)
	_field.size = Vector2(126, 22)
	_field.max_length = 14
	_field.text = last_player_name
	_field.caret_column = _field.text.length()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.caret_blink = true
	_field.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_field.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["MingLiU", "細明體", "PMingLiU", "Noto Serif CJK TC"])
	_field.add_theme_font_override("font", font)
	_field.add_theme_font_size_override("font_size", 18)
	_field.add_theme_color_override("font_color", Color.WHITE)
	# Preserve the stock field's GDI glyphs until the player starts editing.
	if _field.text == DEFAULT_NAME:
		_default_glyphs = Atlas.load_tile("res://assets/original_default_player_name.png")
		if _default_glyphs != null:
			_field.self_modulate.a = 0
	_field.text_changed.connect(_name_changed)
	_field.text_submitted.connect(func(_value): _accept_name())
	_field.gui_input.connect(func(event):
		if event is InputEventKey and event.pressed:
			_start_editing_name()
			if event.keycode == KEY_ESCAPE:
				_field.accept_event()
				canceled.emit())
	_field.grab_focus()


func _start_editing_name() -> void:
	if _default_glyphs != null:
		_default_glyphs = null
		_field.self_modulate.a = 1
		queue_redraw()


func _name_changed(value: String) -> void:
	_start_editing_name()
	# NetTask gives SysIME 15 bytes including NUL. Chinese glyphs occupy two bytes.
	var used := 0
	for i in value.length():
		used += 1 if value.unicode_at(i) < 128 else 2
		if used > 14:
			var caret := mini(_field.caret_column, i)
			_field.text = value.left(i)
			_field.caret_column = caret
			return


func _fit() -> void:
	if _field_layer != null:
		var ratio := _ratio()
		_field_layer.position = (size - CANVAS * ratio) * 0.5
		_field_layer.scale = Vector2.ONE * ratio
	queue_redraw()


func _ratio() -> float:
	return minf(size.x / CANVAS.x, size.y / CANVAS.y)


func _move_pointer(point: Vector2) -> void:
	var ratio := _ratio()
	if ratio > 0:
		_pointer = ((point - (size - CANVAS * ratio) * 0.5) / ratio).floor()
	queue_redraw()


func _inside(rect: Rect2i) -> bool:
	return _pointer.x > rect.position.x and _pointer.y > rect.position.y and _pointer.x < rect.end.x and _pointer.y < rect.end.y


func _hit(regions: Array) -> int:
	for i in regions.size():
		if _inside(regions[i]):
			return i
	return -1


func _play_effect(file: String) -> void:
	var path := data_root.path_join("SOUND/PLW/COMMON/" + file)
	if FileAccess.file_exists(path):
		_effects.stream = AudioStreamWAV.load_from_file(path)
		if _effects.stream != null:
			_effects.play()


func _option_choice() -> void:
	if _inside(OPTION_OK):
		_close_options()
		return
	for channel in 3:
		for value in 10:
			if _inside(Rect2i(424 + value * 22, 338 + channel * 30, 22, 22)):
				if value != AudioOptions.levels[channel]:
					AudioOptions.set_level(channel, value)
					if channel == 1:
						_play_effect("NTA1.WAV")
					elif channel == 2:
						var path := data_root.path_join("SOUND/VOICE/V006/V006_043_01.MP3")
						if FileAccess.file_exists(path):
							_speech.stream = AudioStreamMP3.load_from_file(path)
							if _speech.stream != null:
								_speech.play()
				return


func _close_options() -> void:
	if AudioOptions.save() != OK:
		_return_after_notice = true
		_notice.title = "音量調節"
		_notice.dialog_text = "無法儲存音量設定。本次遊戲仍會使用所選音量。"
		_notice.ok_button_text = "返回標題"
		_notice.popup_centered()
		return
	canceled.emit()


func _accept_name() -> void:
	if _field.text.is_empty():
		_field.grab_focus()
		return
	last_player_name = _field.text
	_field_layer.hide()
	_connection_page = true
	_play_effect("ON.WAV")
	grab_focus()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_move_pointer(event.position)
		_left_held = bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_move_pointer(event.position)
		_left_held = event.pressed
		accept_event()
		if event.pressed:
			return
		if _textures.is_empty():
			canceled.emit()
		elif action == "option":
			_option_choice()
		elif not _connection_page:
			match _hit(NAME_HITS):
				0: _accept_name()
				1: canceled.emit()
				_:
					_start_editing_name()
					_field.grab_focus()
		else:
			match _hit(CONNECTION_HITS):
				0, 1:
					_play_effect("ON.WAV")
					_notice.title = "多人連線"
					_notice.dialog_text = "此重製版尚未接通原版的多人網路服務。"
					_notice.popup_centered()
				2: canceled.emit()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		accept_event()
		if action == "option":
			_close_options()
		else:
			canceled.emit()


func _region(sheet: int, at: Vector2, source: Rect2) -> void:
	draw_texture_rect_region(_textures[sheet], Rect2(at, source.size), source)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var ratio := _ratio()
	draw_set_transform((size - CANVAS * ratio) * 0.5, 0, Vector2.ONE * ratio)
	if _textures.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(80, 382), "無法讀取畫面素材。點選返回標題。", HORIZONTAL_ALIGNMENT_CENTER, 864, 21)
		return
	if action == "option":
		_region(2, Vector2.ZERO, Rect2(Vector2.ZERO, CANVAS))
		_region(1, OPTION_ORIGIN, Rect2(0, 0, 400, 171))
		if _left_held and _inside(OPTION_OK):
			_region(1, Vector2(312, 431), Rect2(0, 171, 400, 29))
		for channel in 3:
			var value := AudioOptions.levels[channel]
			_region(1, Vector2(424 + value * 22, 338 + channel * 30), Rect2(value * 22, 200, 22, 22))
	else:
		_region(7, Vector2.ZERO, Rect2(Vector2.ZERO, CANVAS))
		if _connection_page:
			_region(2, CONNECTION_ORIGIN, Rect2(0, 0, 293, 142))
			var index := _hit(CONNECTION_HITS)
			if _left_held and index >= 0:
				_region(2, CONNECTION_ORIGIN + Vector2(0, [32, 67, 100][index]), CONNECTION_PRESSED[index])
		else:
			_region(1, NAME_ORIGIN, Rect2(0, 0, 270, 107))
			if _default_glyphs != null:
				draw_texture(_default_glyphs, Vector2(446, 372))
			var index := _hit(NAME_HITS)
			if _left_held and index >= 0:
				_region(1, NAME_ORIGIN + Vector2(136 * index, 69), NAME_PRESSED[index])
	if Rect2(Vector2.ZERO, CANVAS).has_point(_pointer):
		draw_texture(_textures[0], _pointer)
