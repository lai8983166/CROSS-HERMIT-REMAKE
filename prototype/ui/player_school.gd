extends "res://ui/player_original_panel.gd"
signal return_to_title
signal load_requested
signal depart_requested
signal save_requested
signal next_year_requested
const Cycle := preload("res://sim/school_cycle_session.gd")
const DISABLED := Color8(1,1,1,144)
const TEXT_ROWS := 11
var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player_april_text.json"))
var fields := {}
var levels := {}
var jobs := {}
var score := 0
var mission := 0
var can_depart := false
var can_save := false
var final_school := false
var selected := -1
var tab := 0
var scroll := 0
var confirming := false
var portraits := {}
var moods := {}
var mood_tick := 0.0
var mood_step := 0


func _ready() -> void:
	super()
	var atlases := read_sheets("MENU/HANDATA.BIN",[0,2,3,4,11])
	if atlases.has(0) and fields.group_teachers[0] == 101 and mission in [1,2]:
		_load_class_animation(atlases[0])
	set_process(not moods.is_empty())
	for role in fields.teachers + fields.students:
		if role >= 1 and role <= 33 or role >= 101 and role <= 118: continue
		var path := "res://assets/school/portrait_%d.png" % role
		if FileAccess.file_exists(path): portraits[role] = Atlas.load_tile(path)


func _load_class_animation(background: Image) -> void:
	# DxAnim block 5 supplies each cropped frame's location inside the 64×56
	# badge. The class animation draws a 204/255 additive glow behind the face.
	var raw := FileAccess.get_file_as_bytes(data_root.path_join("MENU/ANMHAN.BIN"))
	if raw.size() < 36 or raw.decode_u32(0) != raw.size() or raw.decode_u32(4) != 7: return
	var rects := raw.decode_u32(28)
	var frames := raw.decode_u32(32)
	for step: Array in texts.class_animation:
		var front := int(step[1])
		if moods.has(front): continue
		var result := background.get_region(Rect2i(140,94,64,56))
		for id: int in [int(step[2]),front]:
			var table := frames + 8 + 4 * id
			if table + 4 > raw.size() or rects + 8 * id + 8 > frames: return
			var start := frames + raw.decode_u32(table)
			if start + 54 > raw.size(): return
			var image := Atlas._bmp(raw.slice(start,start+raw.decode_u32(start+2)))
			if image == null: return
			var pos := Vector2i(raw.decode_s16(rects+8*id+4),raw.decode_s16(rects+8*id+6))
			if not Rect2i(Vector2i.ZERO,result.get_size()).encloses(Rect2i(pos,image.get_size())): return
			if id == front:
				result.blend_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),pos)
			else:
				for y in image.get_height():
					for x in image.get_width():
						var glow := image.get_pixel(x,y)
						if glow.a > 0:
							var dest := pos + Vector2i(x,y)
							result.set_pixelv(dest,(result.get_pixelv(dest) + glow * 0.8).clamp())
		moods[front] = ImageTexture.create_from_image(result)


func _process(delta: float) -> void:
	mood_tick += delta * 60
	while mood_tick >= texts.class_animation[mood_step][0]:
		mood_tick -= texts.class_animation[mood_step][0]
		mood_step = (mood_step + 1) % texts.class_animation.size()
		queue_redraw()


func _name_for(role: int) -> String:
	return Cycle.Player.source().speakers.get(str(role),str(role))


func _cell(x: int,y: int,role: int, selectable := true) -> void:
	if role < 0: return
	var student := role >= 1 and role <= 33
	if student or (role >= 101 and role <= 118):
		var sheet := 2 if student else 3
		var index := role - (1 if student else 101)
		var per_column := 14 if student else 7
		sprite(sheet,x,y,76,72,(index / per_column) * 76,(index % per_column) * 72)
		sprite(sheet,x+4,y+75,64,16,304 if student else 228,16*index)
		if student:
			var job: int = jobs.get(role,{3:10,4:6,9:7}.get(role,0))
			if job in range(1,31): sprite(0,x,y,20,20,488+20*(((job-1)%10)/2),902)
	elif portraits.has(role):
		draw_texture_rect(portraits[role],Rect2(x,y,76,72),false)
		caption(x-4,y+88,_name_for(role),15,83,HORIZONTAL_ALIGNMENT_CENTER)
	if selectable and selected == role: draw_rect(Rect2(x-2,y-2,80,93),Color.WHITE,false,1)


func _lines() -> Array:
	if selected >= 0: return [_name_for(selected),"Lv.%d" % levels.get(selected,1)]
	if mission in [1,2]: return texts.missions[mission-1][tab]
	return ["%d月 第%d週" % [(int(fields.date[0])-1)%12+1,fields.date[1]],"學級經驗積分　%d" % score]


func _number(x: int,y: int,value: int,small := false) -> void:
	var w := 10 if small else 12
	var h := 10 if small else 14
	for digit in "%02d" % clampi(value,0,99):
		sprite(0,x,y,w,h,364+int(digit)*w,970 if small else 956)
		x += w-1


func _draw() -> void:
	begin_drawing()
	sprite(0,0,0,1024,768)
	for row in fields.groups.size():
		var y: int = 79+97*row
		var teacher: int = fields.group_teachers[row]
		if teacher >= 0: sprite(0,96,y-2,36,36,408,768)
		else: sprite(0,96,y+34,36,36,408,804)
		if teacher < 0:
			draw_rect(Rect2(6,y-2,530,95),DISABLED)
			continue
		_cell(12,y,teacher)
		for slot in 4: _cell(220+78*slot,y,fields.groups[row][slot])
		draw_rect(Rect2(96,y+71,116,22),DISABLED)
		if row == 0:
			if not moods.is_empty():
				draw_texture(moods[int(texts.class_animation[mood_step][1])],Vector2(140,94))
			sprite(0,3,74,536,102,488,922)
	if mission in [1,2]:
		var tile_y := 22*(mission-1)
		sprite(4,96,47,116,22,0,tile_y)
		sprite(4,567,71,164,22,0,tile_y)
		sprite(4,683,71,44,22,284,418)
		sprite(0,680,44,50,26,504,768)
		sprite(0,929,71,92,24,140,960)
		sprite(0,553,68,181,28,225,920)
		_number(994,112,0)
		_number(994,143,0)
		draw_rect(Rect2(930,104,90,60),DISABLED)
	sprite(0,[566,681,794,907][tab],168,116,30,0,768+30*tab)
	var lines := _lines()
	var first := mini(scroll,maxi(0,lines.size()-TEXT_ROWS))
	for i in mini(TEXT_ROWS,lines.size()-first): caption(580,230+17*i,str(lines[first+i]),15)
	_number(54,580,fields.students.size()-_assigned(),true)
	_number(84,580,fields.students.size(),true)
	_number(54,677,fields.teachers.size()-(5-fields.group_teachers.count(-1)),true)
	_number(84,677,fields.teachers.size(),true)
	sprite(0,2,595,106,26,226,768)
	if fields.group_teachers[0] >= 0: _cell(573,467,fields.group_teachers[0],false)
	for y in [477,508,539]: _number(994,y,0)
	draw_rect(Rect2(562,438,461,325),DISABLED)
	if not can_depart and not final_school: draw_rect(Rect2(213,40,323,34),DISABLED)
	if not can_save: draw_rect(Rect2(98,4,62,28),DISABLED)
	if confirming:
		draw_rect(Rect2(362,323,300,120),Color8(8,8,8,216))
		sprite(11,377,338,270,91)
		caption(426,363,"進行預定的行程",15)
		caption(459,380,"確定這樣就可以了嗎？",15)
	draw_pointer()


func _assigned() -> int:
	var total := 0
	for group in fields.groups: total += group.size()-group.count(-1)
	return total


func _gui_input(event: InputEvent) -> void:
	_input_pointer(event)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			accept_event()
			if confirming:
				confirming = false
				queue_redraw()
			else: return_to_title.emit()
		elif confirming and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
			accept_event()
			confirming = false
			depart_requested.emit()
		return
	if not event is InputEventMouseButton or not event.pressed or not CANVAS.has_point(pointer): return
	var p := pointer
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if not confirming and Rect2(562,198,461,229).has_point(p):
			_scroll(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT: return
	accept_event()
	if confirming:
		if Rect2(405,390,103,30).has_point(p):
			confirming = false
			depart_requested.emit()
		elif Rect2(517,390,103,30).has_point(p): confirming = false
	elif Rect2(910,0,114,34).has_point(p): return_to_title.emit()
	elif Rect2(6,0,87,34).has_point(p): load_requested.emit()
	elif Rect2(95,0,70,34).has_point(p) and can_save: save_requested.emit()
	elif Rect2(213,39,323,36).has_point(p):
		if final_school: next_year_requested.emit()
		elif can_depart: confirming = true
	elif Rect2(566,168,452,29).has_point(p):
		tab = clampi(floori((p.x-566)/113),0,3)
		selected = -1
		scroll = 0
	elif Rect2(997,200,24,216).has_point(p):
		_scroll([-TEXT_ROWS,-1,1,TEXT_ROWS][floori((p.y-200)/54)])
	elif Rect2(4,76,532,485).has_point(p):
		var row := floori((p.y-76)/97.0)
		if p.x < 89: selected = fields.group_teachers[row]
		elif p.x >= 216 and p.x < 528: selected = fields.groups[row][floori((p.x-216)/78.0)]
		scroll = 0
	queue_redraw()


func _scroll(rows: int) -> void:
	scroll = clampi(scroll+rows,0,maxi(0,_lines().size()-TEXT_ROWS))
	queue_redraw()
