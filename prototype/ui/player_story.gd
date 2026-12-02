extends "res://ui/player_adv_canvas.gd"
## Each visible native board keeps its actor, expression and previously written lines.
signal proceed
signal choice_selected(index: int)

var chapter_card := true
var card_asset := "TC0401"
var card: Texture2D
var frame: Texture2D
var page_text := ""
var speaker := ""
var remaining := 600.0 / 60.0
var reader: RefCounted
var selection := 0
var page_age := 1.0
var panel_order: Array = []


func _ready() -> void:
	super()
	card = adv_texture(card_asset + ".BIN")
	frame = adv_texture("GYBC_00.BIN")
	if frame: Atlas.use_software_cursor(self)


func show_page(player: RefCounted) -> void:
	chapter_card = false
	reader = player
	page_text = player.text.replace(String.chr(92) + "n",String.chr(10))
	speaker = player.speaker if player.speaker_id < 1000 else ""
	selection = 0
	panel_order = player.panels.keys()
	panel_order.sort_custom(func(a,b): return layout.boards[a].layer < layout.boards[b].layer)
	# The initial narration follows the separately timed TC0401 card.
	page_age = 1.0 if player.chapter == "003" and player.page_indices.has(0) else 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if chapter_card:
		remaining -= delta
		if remaining <= 0: proceed.emit()
	elif page_age < 1:
		page_age += delta
		queue_redraw()


func _choice_box(index: int) -> Rect2:
	var count: int = reader.options.size()
	return Rect2(272,384 - 22 * count + 44 * index,480,42)


func _gui_input(event: InputEvent) -> void:
	var menu: bool = reader != null and reader.status == "menu"
	if event is InputEventMouse:
		pointer = logical_point(event.position)
		if menu:
			for i in reader.options.size():
				if _choice_box(i).has_point(pointer): selection = i
		queue_redraw()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if not CANVAS.has_point(pointer): return
		if menu:
			if not _choice_box(selection).has_point(pointer): return
			accept_event()
			choice_selected.emit(selection)
		else:
			accept_event()
			proceed.emit()
	elif event is InputEventKey and event.pressed and not event.echo:
		if menu and event.keycode in [KEY_UP,KEY_DOWN]:
			selection = posmod(selection + (1 if event.keycode == KEY_DOWN else -1),reader.options.size())
			accept_event()
			queue_redraw()
		elif event.keycode in [KEY_SPACE,KEY_ENTER,KEY_KP_ENTER,KEY_RIGHT]:
			accept_event()
			if menu: choice_selected.emit(selection)
			else: proceed.emit()


func _draw() -> void:
	begin_drawing()
	if chapter_card:
		if card: draw_texture(card,Vector2(0,324))
	elif reader != null:
		var background_alpha := minf(1.0,page_age * 4.0) if reader.background_changed else 1.0
		draw_background(reader.background,Color(1,1,1,background_alpha))
		# Full-height actors stand behind both panels. Small portraits overlap
		# their own frame and end just above its nameplate.
		for slot: int in panel_order:
			if layout.boards[slot].body: _actor(slot)
		for slot: int in panel_order:
			_board(slot)
		if reader.status == "menu": _draw_choices()
	if frame and CANVAS.has_point(pointer):
		draw_piece(frame,pointer,Rect2(424,24,30,30))


func _actor(slot: int) -> void:
	var art: Dictionary = layout.actors.get(str(reader.boards.get(slot,-1)),{})
	if art.is_empty() or not reader.panels[slot]: return
	var board: Dictionary = layout.boards[slot]
	var where := Vector2(board.actor[0],board.actor[1])
	var opacity := minf(1.0,page_age * 4.0) if slot in reader.entering_panels else 1.0
	var tint := Color(1,1,1,opacity)
	if board.body:
		var texture := adv_texture(art.body)
		draw_piece(texture,where,Rect2(0,0,512,768),tint)
		var expression := clampi(reader.expressions.get(slot,0),0,7)
		var face := Rect2((expression % 4) * 128,768 + (expression / 4) * 128,128,128)
		draw_piece(texture,where + Vector2(art.face_at[0],art.face_at[1]),face,tint)
	else:
		var texture := adv_texture(art.portrait)
		draw_piece(texture,where,Rect2(0,0,256,296),tint)
		var target: Array = art.portrait_target
		var uv: Array = art.portrait_uv
		draw_piece(texture,where + Vector2(target[0],target[1]),Rect2(uv[0],uv[1],target[2],target[3]),tint)


func _board(slot: int) -> void:
	var board: Dictionary = layout.boards[slot]
	var fill: Array = board.fill
	draw_rect(Rect2(fill[0],fill[1],fill[2],fill[3]),Color(34.0/255,52.0/255,56.0/255,0.8))
	var origin := Vector2(board.frame[0],board.frame[1])
	for piece: Array in layout.pieces[int(board.style)]:
		draw_piece(frame,origin + Vector2(piece[0],piece[1]),Rect2(piece[2],piece[3],piece[4],piece[5]))
	if not board.body and int(board.style) >= 4: _actor(slot)
	var name_text: String = reader.catalog.speakers.get(str(reader.boards.get(slot,-1)),"")
	if not name_text.is_empty():
		write_text(Vector2(board.name[0] - 160,board.name[1] + 7),name_text,18,HORIZONTAL_ALIGNMENT_CENTER,320)
	var where := Vector2(board.text[0] + 3,board.text[1] + 18)
	var lines: Array = reader.panel_text.get(slot,[])
	var first_new: int = reader.new_text.get(slot,lines.size())
	for i in lines.size():
		# The native text fade is 24 updates. Already visible lines on both
		# boards stay opaque when the script appends the next utterance.
		var opacity := minf(1.0,page_age * 60.0 / 24.0) if i >= first_new else 1.0
		var line: String = lines[i]
		for part in line.replace(String.chr(92) + "n",String.chr(10)).split(String.chr(10)):
			write_text(where,part,20,HORIZONTAL_ALIGNMENT_LEFT,-1,Color(1,1,1,opacity))
			where.y += 24
	if slot == reader.active and reader.status == "page":
		var arrow := Vector2(board.wait[0],board.wait[1] + (8 if int(board.style) >= 2 else 0))
		draw_colored_polygon(PackedVector2Array([arrow,arrow + Vector2(16,0),arrow + Vector2(8,14)]),Color.WHITE)


func _draw_choices() -> void:
	for i in reader.options.size():
		var rect := _choice_box(i)
		draw_rect(rect,Color8(56,66,61) if i == selection else Color8(27,42,45))
		draw_rect(rect,Color8(191,178,147),false,2)
		write_text(rect.position + Vector2(0,28),reader.options[i],20,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x)
