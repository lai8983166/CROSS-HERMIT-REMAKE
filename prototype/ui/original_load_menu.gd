extends Control
## Title LOAD, drawn from SLPROG sheet 5. The stock atlas includes all idle buttons.
signal selected(path: String)
signal canceled
signal sound_requested(filename: String)

const Atlas := preload("res://ui/original_ui_atlas.gd")
const CANVAS := Vector2(1024, 768)
const ARCHIVE := "SLPROG/SLPROG.BIN"
const VISIBLE_ROWS := 30
const ROW_HEIGHT := 14
# 0x4D5B70 includes the right and bottom endpoint. Godot Rect2i excludes them.
const LIST_HIT := Rect2i(176, 190, 661, ROW_HEIGHT * VISIBLE_ROWS)
const LOAD_HIT := Rect2i(320, 626, 142, 32)
const CANCEL_HIT := Rect2i(567, 626, 142, 32)
const LOAD_MASK := Rect2(319, 625, 141, 31)
const SCROLL_TOP := Vector2i(843, 183)
const SCROLL_HIT_SIZE := Vector2i(21, 106)
const SCROLL_PITCH := 109

var data_root := ""
var _entries: Array = []
var _first := 0
var _selection := -1
var _pointer := Vector2i(-1, -1)
var _pressed_scroll := -1
var _press_left := 0.0
var _sheet: Texture2D
var _disabled_button: Texture2D
var _cursor: Texture2D
var _font := SystemFont.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	if data_root.is_empty():
		data_root = OS.get_environment("CROSS_HERMIT_DATA")
	if data_root.is_empty():
		data_root = ProjectSettings.globalize_path("res://").path_join("../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	var images := Atlas.load_images(data_root.path_join(ARCHIVE), [5, 0])
	if images.has(5):
		_sheet = ImageTexture.create_from_image(images[5])
		_disabled_button = _masked_button(images[5])
		_cursor = ImageTexture.create_from_image(images[0].get_region(Rect2i(0, 0, 40, 40)))
		Atlas.use_software_cursor(self)
	_font.font_names = PackedStringArray(["MingLiU", "細明體", "PMingLiU", "Noto Serif CJK TC"])
	_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	visibility_changed.connect(_visibility_changed)
	mouse_entered.connect(func(): _move_pointer(get_local_mouse_position()))
	mouse_exited.connect(func(): _move_pointer(Vector2(-1, -1)))
	resized.connect(queue_redraw)
	set_process(false)
	_visibility_changed()


func _masked_button(image: Image) -> Texture2D:
	# The original blits ARGB 0xA0010101 over this part of the LOAD button.
	# D3D rounds once after combining both terms. Bake this small region so
	# compatibility drivers with different alpha-blend rounding agree.
	var region := image.get_region(Rect2i(LOAD_MASK))
	var pixels := region.get_data()
	for i in range(0, pixels.size(), 4):
		for c in 3:
			@warning_ignore("integer_division")
			pixels[i + c] = (pixels[i + c] * 95 + 160 + 127) / 255
	return ImageTexture.create_from_image(Image.create_from_data(region.get_width(), region.get_height(), false, Image.FORMAT_RGBA8, pixels))


func set_entries(rows: Array) -> void:
	_entries = rows.duplicate()
	_selection = -1
	_first = 0
	_pressed_scroll = -1
	_press_left = 0
	queue_redraw()


func _visibility_changed() -> void:
	if is_visible_in_tree():
		grab_focus()
		_move_pointer(get_local_mouse_position())
	else:
		_pointer = Vector2i(-1, -1)
		_pressed_scroll = -1
		set_process(false)


func _scale_factor() -> float:
	return minf(size.x / CANVAS.x, size.y / CANVAS.y)


func _move_pointer(point: Vector2) -> void:
	var factor := _scale_factor()
	if factor > 0:
		_pointer = Vector2i(((point - (size - CANVAS * factor) * 0.5) / factor).floor())
	queue_redraw()


func _row_at(point: Vector2i) -> int:
	if not LIST_HIT.has_point(point):
		return -1
	@warning_ignore("integer_division")
	var row := _first + (point.y - LIST_HIT.position.y) / ROW_HEIGHT
	return row if row < _entries.size() else -1


func _scroll(button: int) -> void:
	sound_requested.emit("ON.WAV")
	var last := maxi(0, _entries.size() - VISIBLE_ROWS)
	match button:
		0: _first = 0
		1: _first = maxi(0, _first - 1)
		2: _first = mini(last, _first + 1)
		3: _first = last
	_pressed_scroll = button
	_press_left = 8.0 / 60.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_press_left -= delta
	if _press_left <= 0:
		_pressed_scroll = -1
		set_process(false)
		queue_redraw()


func _confirm(mouse_press := false) -> void:
	var can_load := _selection >= 0 and _selection < _entries.size()
	# 0x4D7E80 sounds a left press before checking the selection index.
	if can_load or mouse_press:
		sound_requested.emit("ON.WAV")
	if can_load:
		selected.emit(str(_entries[_selection].path))


func _cancel() -> void:
	sound_requested.emit("OFF.WAV")
	canceled.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_move_pointer(event.position)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		if CANCEL_HIT.has_point(_pointer):
			_cancel()
		elif LOAD_HIT.has_point(_pointer):
			_confirm(true)
		else:
			var row := _row_at(_pointer)
			if row >= 0:
				_selection = row
				sound_requested.emit("ON.WAV")
			for i in 4:
				var rect := Rect2i(SCROLL_TOP + Vector2i(0, i * SCROLL_PITCH), SCROLL_HIT_SIZE)
				if rect.has_point(_pointer):
					_scroll(i)
					break
		queue_redraw()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				accept_event()
				_cancel()
			KEY_ENTER, KEY_KP_ENTER:
				accept_event()
				_confirm()
			KEY_UP, KEY_DOWN:
				accept_event()
				if _entries.is_empty():
					return
				if _selection < 0:
					_selection = _first
				else:
					_selection = clampi(_selection + (1 if event.keycode == KEY_DOWN else -1), 0, _entries.size() - 1)
				_first = clampi(_first, _selection - VISIBLE_ROWS + 1, _selection)
				sound_requested.emit("ON.WAV")
				queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var factor := _scale_factor()
	if factor <= 0:
		return
	draw_set_transform((size - CANVAS * factor) * 0.5, 0, Vector2.ONE * factor)
	var canvas := Rect2(Vector2.ZERO, CANVAS)
	if _sheet:
		draw_texture_rect_region(_sheet, canvas, canvas)
	else:
		draw_string(_font, Vector2(176, 156), "LOAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
		draw_string(_font, Vector2(176, 180), "缺少 " + ARCHIVE, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		draw_string(_font, Vector2(361, 647), "LOAD")
		draw_string(_font, Vector2(609, 647), "取消")
		for i in 4:
			draw_string(_font, Vector2(843, 240 + i * SCROLL_PITCH), ["⇈", "↑", "↓", "⇊"][i])
	if _selection < 0:
		if _disabled_button:
			draw_texture(_disabled_button, LOAD_MASK.position)
		else:
			draw_rect(LOAD_MASK, Color8(1, 1, 1, 160))
	if _pressed_scroll >= 0 and _sheet:
		var source := Rect2(24 * _pressed_scroll, 768, 24, 109)
		draw_texture_rect_region(_sheet, Rect2(Vector2(841, 181 + SCROLL_PITCH * _pressed_scroll), source.size), source)
	var hovered := _row_at(_pointer)
	for slot in mini(VISIBLE_ROWS, _entries.size() - _first):
		var row := _first + slot
		var y := 190 + slot * ROW_HEIGHT
		var stripe := Rect2(173, y, 664, 13)
		if row == hovered:
			draw_rect(stripe, Color8(32, 160, 0, 128))
		if row == _selection:
			draw_rect(stripe, Color8(192, 160, 0, 160))
		var entry: Dictionary = _entries[row]
		draw_string(_font, Vector2(178, y + 10), str(entry.name), HORIZONTAL_ALIGNMENT_LEFT, 441, 11)
		draw_string(_font, Vector2(626, y + 10), str(entry.date), HORIZONTAL_ALIGNMENT_LEFT, 103, 11)
		draw_string(_font, Vector2(734, y + 10), str(entry.time), HORIZONTAL_ALIGNMENT_LEFT, 104, 11)
	if _cursor and canvas.has_point(Vector2(_pointer)):
		draw_texture(_cursor, Vector2(_pointer))
