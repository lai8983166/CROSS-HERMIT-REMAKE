extends Control
## The original TitleTask draws one background with the type and five idle buttons baked in.
signal chosen(action: String)
signal idle_restarted
signal idle_opening

const Atlas := preload("res://ui/original_ui_atlas.gd")
const AudioOptions := preload("res://sim/original_audio_options.gd")
const CANVAS := Vector2(1024, 768)
const ACTIONS := ["new_game", "load", "exit", "multi", "option"]
# 0x60CEB0, 0x60CED8 and 0x60CF00. The original hit test excludes all four edges.
const BUTTONS := [
	Rect2i(215, 492, 207, 32), Rect2i(215, 524, 207, 33), Rect2i(215, 557, 207, 30),
	Rect2i(422, 492, 103, 32), Rect2i(422, 524, 103, 33),
]
const PRESSED := [
	Rect2i(0, 0, 207, 32), Rect2i(0, 32, 207, 33), Rect2i(0, 65, 207, 28),
	Rect2i(207, 0, 103, 32), Rect2i(207, 32, 103, 33),
]
const EXIT_ORIGIN := Vector2i(377, 324)
const EXIT_HITS := [Rect2i(404, 376, 103, 28), Rect2i(517, 376, 102, 28)]
const VERSION_TILE := "res://assets/original_title_version.png"
const INTRO_FRAMES := 384

var data_root := ""
var confirming_exit := false
var _textures := {}
var _version: Texture2D
var _click := AudioStreamPlayer.new()
var _music := AudioStreamPlayer.new()
var _pointer := Vector2(-1, -1)
var _mouse_down := false
var _key_focus := -1
var _selected := -1
var _feedback_frames := 0.0
var _intro_frame := 0.0
var _departure := ""
var _departure_frame := 0.0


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
	var images := Atlas.load_images(data_root.path_join("TACTICS/TITLE.BIN"), [0, 1, 2, 6])
	for id in images:
		_textures[id] = ImageTexture.create_from_image(images[id])
	if not _textures.is_empty():
		Atlas.use_software_cursor(self)
	add_child(_click)
	AudioOptions.route(_click, AudioOptions.SFX)
	var sound := data_root.path_join("SOUND/PLW/COMMON/E_SE04.WAV")
	if FileAccess.file_exists(sound):
		_click.stream = AudioStreamWAV.load_from_file(sound)
	add_child(_music)
	AudioOptions.route(_music, AudioOptions.MUSIC)
	var track := data_root.path_join("SOUND/BGM/TITLESE.MP3")
	if FileAccess.file_exists(track):
		_music.stream = AudioStreamMP3.load_from_file(track)
	# 0x45FF30 draws the version separately. This small tile retains the original 1.2 font.
	_version = Atlas.load_tile(VERSION_TILE)
	mouse_entered.connect(_pointer_entered)
	mouse_exited.connect(_pointer_exited)
	visibility_changed.connect(_visibility_changed)
	resized.connect(queue_redraw)
	_visibility_changed()


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		_music.stop()
		_pointer_exited()
		return
	confirming_exit = false
	_key_focus = -1
	_selected = -1
	_feedback_frames = 0
	_intro_frame = 0
	_departure = ""
	_music.volume_db = 0
	if _music.stream != null:
		_music.play()
	grab_focus()
	if Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()):
		_pointer_entered()
	queue_redraw()


func _pointer_entered() -> void:
	_pointer = _logical(get_local_mouse_position())
	queue_redraw()


func _pointer_exited() -> void:
	_pointer = Vector2(-1, -1)
	_mouse_down = false
	queue_redraw()


func _ratio() -> float:
	return minf(size.x / CANVAS.x, size.y / CANVAS.y)


func _logical(point: Vector2) -> Vector2:
	var ratio := _ratio()
	if ratio <= 0:
		return Vector2(-1, -1)
	return ((point - (size - CANVAS * ratio) * 0.5) / ratio).floor()


func _hit(point: Vector2) -> int:
	var regions := EXIT_HITS if confirming_exit else BUTTONS
	for i in regions.size():
		var rect: Rect2i = regions[i]
		if point.x > rect.position.x and point.y > rect.position.y and point.x < rect.end.x and point.y < rect.end.y:
			return i
	return -1


func allows_idle() -> bool:
	return is_visible_in_tree() and _intro_frame >= INTRO_FRAMES and not confirming_exit and _selected < 0 and _departure.is_empty()


func leave_for_opening() -> void:
	if allows_idle():
		_depart("idle")


func _depart(action: String) -> void:
	_departure = action
	_departure_frame = 0
	queue_redraw()


func _advance_departure(frames: float) -> void:
	if _departure == "finished":
		return
	_departure_frame += frames
	queue_redraw()
	if _departure_frame < 32:
		return
	if _music.playing and _departure_frame < 122:
		# The original music player fades from its configured gain to an absolute -50 dB.
		var initial: float = AudioOptions.MEDIA_DB[AudioOptions.levels[0]]
		_music.volume_db = (-50.0 - initial) * (_departure_frame - 32) / 90.0
		return
	_music.stop()
	var action := _departure
	_departure = "finished"
	if action == "idle":
		idle_opening.emit()
	else:
		chosen.emit(action)


func _select(index: int) -> void:
	if index < 0 or _selected >= 0:
		return
	_selected = index
	_feedback_frames = 4.0 if confirming_exit else 8.0
	if _click.stream != null:
		_click.play()
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _departure.is_empty():
		_advance_departure(delta * 60.0)
	elif _intro_frame < INTRO_FRAMES:
		_intro_frame = minf(INTRO_FRAMES, _intro_frame + delta * 60.0)
		queue_redraw()
	elif _selected >= 0:
		_feedback_frames -= delta * 60.0
		if _feedback_frames > 0:
			return
		var choice := _selected
		_selected = -1
		_key_focus = -1
		queue_redraw()
		if confirming_exit:
			confirming_exit = false
			if choice == 0:
				_depart("exit")
			else:
				idle_restarted.emit()
		elif ACTIONS[choice] == "exit":
			confirming_exit = true
		else:
			_depart(ACTIONS[choice])


func _gui_input(event: InputEvent) -> void:
	if not _departure.is_empty():
		return
	if event is InputEventMouseMotion:
		_pointer = _logical(event.position)
		_mouse_down = bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)
		_key_focus = -1
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer = _logical(event.position)
		_mouse_down = event.pressed
		_key_focus = -1
		if _intro_frame < INTRO_FRAMES:
			if event.pressed and _intro_frame >= 204:
				_intro_frame = maxf(_intro_frame, INTRO_FRAMES - 10)
		elif not event.pressed:
			_select(_hit(_pointer))
		accept_event()
		queue_redraw()
	elif event is InputEventKey and event.pressed and not event.echo and _selected < 0 and _intro_frame >= INTRO_FRAMES:
		var count := EXIT_HITS.size() if confirming_exit else BUTTONS.size()
		match event.keycode:
			KEY_TAB, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
				if _key_focus < 0:
					_key_focus = 0
				elif confirming_exit or event.keycode == KEY_TAB:
					var previous: bool = event.shift_pressed or event.keycode in [KEY_LEFT, KEY_UP]
					_key_focus = posmod(_key_focus + (-1 if previous else 1), count)
				elif event.keycode in [KEY_LEFT, KEY_RIGHT]:
					_key_focus = [3, 4, 4, 0, 1][_key_focus]
				elif _key_focus < 3:
					_key_focus = posmod(_key_focus + (1 if event.keycode == KEY_DOWN else -1), 3)
				else:
					_key_focus = 7 - _key_focus
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _key_focus < 0:
					return
				_select(_key_focus)
			KEY_ESCAPE:
				if not confirming_exit:
					return
				_select(1)
			_:
				return
		accept_event()
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var ratio := _ratio()
	draw_set_transform((size - CANVAS * ratio) * 0.5, 0, Vector2.ONE * ratio)
	if _textures.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(80, 382), "無法讀取 TACTICS/TITLE.BIN", HORIZONTAL_ALIGNMENT_CENTER, 864, 21)
		return
	if _intro_frame < 204:
		draw_rect(Rect2(Vector2.ZERO, CANVAS), Color(1, 1, 1, floorf(_intro_frame * 1.25) / 255.0))
		return
	draw_texture_rect_region(_textures[1], Rect2(Vector2.ZERO, CANVAS), Rect2(Vector2.ZERO, CANVAS))
	if _version != null:
		draw_texture(_version, Vector2(885, 743))
	var index := _selected if _selected >= 0 else _key_focus
	if index < 0 and _mouse_down:
		index = _hit(_pointer)
	if confirming_exit:
		draw_texture_rect_region(_textures[6], Rect2(EXIT_ORIGIN, Vector2i(270, 91)), Rect2(0, 0, 270, 91))
		if index >= 0:
			var src := Rect2(index * 135, 91, 135, 29)
			draw_texture_rect_region(_textures[6], Rect2(Vector2(EXIT_ORIGIN) + Vector2(index * 135, 52), src.size), src)
	elif index >= 0:
		var src := Rect2(PRESSED[index])
		draw_texture_rect_region(_textures[2], Rect2(Vector2(BUTTONS[index].position), src.size), src)
	if Rect2(Vector2.ZERO, CANVAS).has_point(_pointer):
		draw_texture(_textures[0], _pointer)
	if not _departure.is_empty():
		draw_rect(Rect2(Vector2.ZERO, CANVAS), Color(0, 0, 0, minf(floorf(_departure_frame) * 8.0 / 255.0, 1.0)))
	elif _intro_frame < 374:
		var alpha := clampf(1.0 - floorf((_intro_frame - 204) * 1.5) / 255.0, 0, 1)
		draw_rect(Rect2(Vector2.ZERO, CANVAS), Color(1, 1, 1, alpha))
