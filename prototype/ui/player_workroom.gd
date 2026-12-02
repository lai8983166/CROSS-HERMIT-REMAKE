extends "res://ui/player_adv_canvas.gd"
signal school_requested

# Original 49FD50 and 4A0760 include both edges of these hit rectangles.
const MAP_BUTTON := Rect2(654,726,142,31)
const SCHOOL_BUTTON := Rect2(847,726,142,31)
const MAP_BACK := Rect2(66,665,195,29)
const TEXT_ROWS := 9
var week := 1
var background_id := 6
var sheets := {}
var map_open := false
var terms: Array = []
var place := -1
var word := -1
var text_offset := 0


func _ready() -> void:
	super()
	for term: Dictionary in layout.terms:
		if term.week <= week: terms.append(term)
	terms.sort_custom(func(a,b): return a.week > b.week)
	var images := Atlas.load_images(data_root.path_join("WORKROOM/WORKROOM.BIN"),[0,1,2])
	for index: int in images:
		sheets[index] = ImageTexture.create_from_image(images[index])
	if sheets.has(0): Atlas.use_software_cursor(self)


func _place_at(point: Vector2) -> int:
	for i in layout.map_geometry.size():
		var region: Array = layout.map_geometry[i]
		if Rect2(region[0],region[1],region[2] + 1,region[3] + 1).has_point(point):
			return i
	return -1


func _word_at(point: Vector2) -> int:
	if point.x < 60 or point.x > 243 or point.y < 79: return -1
	var row := floori((point.y - 79) / 14)
	return row if row < terms.size() else -1


func _display_lines() -> Array:
	if word >= 0: return terms[word].lines
	return layout.places[place + 1]


func _scroll(amount: int) -> void:
	text_offset = clampi(text_offset + amount,0,maxi(0,_display_lines().size() - TEXT_ROWS))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer = logical_point(event.position)
		queue_redraw()
	if event is InputEventKey and event.pressed and not event.echo and map_open:
		match event.keycode:
			KEY_ESCAPE: map_open = false
			KEY_UP: _scroll(-1)
			KEY_DOWN: _scroll(1)
			_: return
		accept_event()
		queue_redraw()
		return
	if not event is InputEventMouseButton or not event.pressed or not CANVAS.has_point(pointer): return
	if map_open and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT: return
	if not map_open:
		if SCHOOL_BUTTON.has_point(pointer):
			accept_event()
			school_requested.emit()
			return
		elif MAP_BUTTON.has_point(pointer):
			map_open = true
			place = -1
			word = -1
			text_offset = 0
		else: return
	elif MAP_BACK.has_point(pointer):
		map_open = false
	elif Rect2(936,561,24,132).has_point(pointer):
		var scroll_button := clampi(floori((pointer.y - 561) / 33),0,3)
		_scroll([-1,-TEXT_ROWS,TEXT_ROWS,1][scroll_button])
	else:
		var location := _place_at(pointer)
		var term := _word_at(pointer)
		if location < 0 and term < 0: return
		place = location
		word = term
		text_offset = 0
	accept_event()
	queue_redraw()


func _draw() -> void:
	begin_drawing()
	draw_background(background_id)
	if sheets.is_empty(): return
	if map_open:
		_draw_map()
	else:
		# 61B080–61B100 contains date suffixes, digit strips and the two active buttons.
		for segment in [[117,44,164,0],[147,44,164,26],[224,44,164,52]]:
			draw_piece(sheets[0],Vector2(segment[0],segment[1]),Rect2(segment[2],segment[3],26,26))
		draw_piece(sheets[0],Vector2(21,28),Rect2(294,252,108,84))
		draw_piece(sheets[0],Vector2(175,18),Rect2(190,62 * (week - 1),52,62))
		draw_piece(sheets[0],Vector2(643,723),Rect2(0,76,164,38))
		draw_piece(sheets[0],Vector2(836,723),Rect2(0,114,164,38))
	if CANVAS.has_point(pointer):
		draw_piece(sheets[0],pointer,Rect2(164,78,20,30))


func _draw_map() -> void:
	draw_piece(sheets[1],Vector2.ZERO,CANVAS)
	var hover := _word_at(pointer)
	for i in terms.size():
		var y := 79 + 14 * i
		if i == word or i == hover:
			draw_rect(Rect2(60,y,183,13),Color(0.13,0.63,0,0.5))
		write_text(Vector2(64,y + 11),terms[i].label,12)
	var hovered_place := _place_at(pointer)
	for i: int in [place,hovered_place]:
		if i < 0: continue
		var position_: Array = layout.map_geometry[i]
		draw_piece(sheets[2],Vector2(position_[4],position_[5]),Rect2((i / 20) * 200,(i % 20) * 50,200,50))
	var lines := _display_lines()
	for i in mini(TEXT_ROWS,lines.size() - text_offset):
		write_text(Vector2(288,577 + i * 14),lines[text_offset + i],12)
