extends Control
## A loaded school's class and roster are rendered from its own records.
signal return_to_title
signal load_requested
signal depart_requested
signal save_requested
signal next_year_requested
const Atlas := preload("res://ui/original_ui_atlas.gd")
const Cycle := preload("res://sim/school_cycle_session.gd")
var data_root := ""
var fields := {}
var levels := {}
var score := 0
var can_depart := false
var can_save := false
var final_school := false
var selected := -1
var sheet: Texture2D
var portraits := {}
var font := SystemFont.new()
var message := ""


func _ready() -> void:
	font.font_names = PackedStringArray(["MingLiU","PMingLiU","Microsoft JhengHei","Noto Serif CJK TC"])
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var images := Atlas.load_images(data_root.path_join("MENU/HANDATA.BIN"),[0])
	if images.has(0): sheet = ImageTexture.create_from_image(images[0])
	for role in fields.teachers + fields.students:
		var path := "res://assets/school/portrait_%d.png" % role
		if FileAccess.file_exists(path):
			portraits[role] = ImageTexture.create_from_image(Image.load_from_file(path))
	focus_mode = Control.FOCUS_ALL
	grab_focus()


func _name_for(role: int) -> String:
	return Cycle.Player.source().speakers.get(str(role),str(role))


func _cell(point: Vector2, role: int) -> void:
	if role < 0: return
	if portraits.has(role):
		draw_texture_rect(portraits[role],Rect2(point,Vector2(73,72)),false)
	draw_string(font,point+Vector2(-2,90),_name_for(role),HORIZONTAL_ALIGNMENT_CENTER,77,16)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
	var factor := minf(size.x/1024.0,size.y/768.0)
	draw_set_transform((size-Vector2(1024,768)*factor)/2,0,Vector2.ONE*factor)
	if sheet:
		draw_texture_rect_region(sheet,Rect2(0,0,1024,768),Rect2(0,0,1024,768))
	# Row 0 starts immediately below the original school toolbar.
	for row in fields.groups.size():
		var y: int = 77+97*row
		_cell(Vector2(10,y),fields.group_teachers[row])
		for slot in 4:
			_cell(Vector2(225+79*slot,y),fields.groups[row][slot])
	var pos := Vector2(576,241)
	draw_string(font,pos,"%d月 第%d週" % [(int(fields.date[0])-1)%12+1,fields.date[1]],HORIZONTAL_ALIGNMENT_LEFT,-1,22)
	draw_string(font,pos+Vector2(0,40),"學級經驗積分　%d" % score,HORIZONTAL_ALIGNMENT_LEFT,-1,19)
	var info := "教師 %d 名　學生 %d 名" % [fields.teachers.size(),fields.students.size()]
	if selected >= 0:
		info = _name_for(selected)
		if levels.has(selected): info += "　Lv.%d" % levels[selected]
	draw_string(font,pos+Vector2(0,76),info,HORIZONTAL_ALIGNMENT_LEFT,-1,19)
	if not message.is_empty():
		draw_multiline_string(font,pos+Vector2(0,117),message,HORIZONTAL_ALIGNMENT_LEFT,400,17)
	if sheet and (can_depart or final_school):
		draw_texture_rect_region(sheet,Rect2(228,41,310,30),Rect2(116,990,310,30))
	if can_save:
		draw_rect(Rect2(95,2,64,31),Color(0,0,0,0.65))
		draw_string(font,Vector2(92,27),"SAVE",HORIZONTAL_ALIGNMENT_CENTER,70,22)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		accept_event()
		return_to_title.emit()
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var factor := minf(size.x/1024.0,size.y/768.0)
	var point: Vector2 = (event.position-(size-Vector2(1024,768)*factor)/2)/factor
	accept_event()
	if Rect2(910,0,114,34).has_point(point): return_to_title.emit()
	elif Rect2(6,0,87,34).has_point(point): load_requested.emit()
	elif Rect2(95,0,70,34).has_point(point) and can_save: save_requested.emit()
	elif Rect2(223,37,318,38).has_point(point):
		if final_school: next_year_requested.emit()
		elif can_depart: depart_requested.emit()
	elif point.y >= 76 and point.y < 561:
		var row := floori((point.y-76)/97.0)
		if point.x < 86: selected = fields.group_teachers[row]
		elif point.x >= 224 and point.x < 540: selected = fields.groups[row][floori((point.x-224)/79.0)]
		queue_redraw()
