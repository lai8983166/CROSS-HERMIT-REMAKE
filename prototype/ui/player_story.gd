extends Control
## Chapter cards and the opening narration use the same 1024x768 coordinates as ADV.
signal proceed
const Atlas := preload("res://ui/original_ui_atlas.gd")
var data_root := ""
var chapter_card := true
var card: Texture2D
var frame: Texture2D
var pointer := Vector2(-1,-1)
var page_text := ""
var speaker := ""
var font := SystemFont.new()
var remaining := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_mode = Control.FOCUS_ALL
	font.font_names = PackedStringArray(["MingLiU","PMingLiU","Microsoft JhengHei","Noto Serif CJK TC"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	for name_id in ["TC0401","GYBC_00"]:
		var images := Atlas.load_images(data_root.path_join("ADV/BIN/" + name_id + ".BIN"),[0])
		if images.has(0):
			var texture := ImageTexture.create_from_image(images[0])
			if name_id == "TC0401": card = texture
			else: frame = texture
	if frame:
		Atlas.use_software_cursor(self)
	pointer = get_local_mouse_position()
	mouse_exited.connect(func(): pointer=Vector2(-1,-1); queue_redraw())
	grab_focus()
	remaining = 600.0 / 60.0


func show_page(player: RefCounted) -> void:
	chapter_card = false
	page_text = player.text.replace(String.chr(92)+"n",String.chr(10))
	speaker = player.speaker if player.speaker_id < 1000 else ""
	queue_redraw()


func _process(delta: float) -> void:
	if chapter_card:
		remaining -= delta
		if remaining <= 0:
			proceed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer = event.position
		queue_redraw()
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (
			event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE,KEY_ENTER,KEY_KP_ENTER,KEY_RIGHT]):
		accept_event()
		proceed.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
	var factor := minf(size.x/1024.0,size.y/768.0)
	draw_set_transform((size-Vector2(1024,768)*factor)/2,0,Vector2.ONE*factor)
	if chapter_card:
		if card:
			draw_texture(card,Vector2(0,324))
		else:
			draw_string(font,Vector2(0,354),"4月 第1週",HORIZONTAL_ALIGNMENT_CENTER,1024,24)
			draw_string(font,Vector2(0,404),"歸來",HORIZONTAL_ALIGNMENT_CENTER,1024,40)
	else:
		_draw_text_box()
	if frame and Rect2(Vector2.ZERO,size).has_point(pointer):
		var at := ((pointer-(size-Vector2(1024,768)*factor)/2)/factor).floor()
		draw_texture_rect_region(frame,Rect2(at,Vector2(30,30)),Rect2(424,24,30,30))


func _draw_text_box() -> void:
	draw_rect(Rect2(274,364,473,154),Color8(27,42,45))
	if frame:
		for piece in [[0,0,100,0,26,176],[487,0,126,0,26,176],[25,0,0,224,462,22],[25,154,0,246,462,22]]:
			var dims := Vector2(piece[4],piece[5])
			draw_texture_rect_region(frame,Rect2(Vector2(256+piece[0],352+piece[1]),dims),Rect2(Vector2(piece[2],piece[3]),dims))
	var line_y := 402
	if not speaker.is_empty():
		draw_string(font,Vector2(313,380),speaker,HORIZONTAL_ALIGNMENT_LEFT,410,18)
	for line in page_text.split(String.chr(10)):
		draw_string(font,Vector2(317,line_y+2),line,HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color8(8,8,8))
		draw_string(font,Vector2(315,line_y),line,HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color.WHITE)
		line_y += 24
	draw_colored_polygon(PackedVector2Array([Vector2(719,475),Vector2(737,475),Vector2(728,491)]),Color.WHITE)
