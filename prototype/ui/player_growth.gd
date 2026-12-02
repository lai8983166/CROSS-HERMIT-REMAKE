extends "res://ui/player_original_panel.gd"
signal scheduled
signal media(cues: Array)
var before := {}
var after := {}
var intro := 0.0
var gain := 0.0
var ratings := []
const INTRO_END := 316.0/60.0
const JOBS: Dictionary = {6:3,7:4,10:5}
var pages: Array = []
var lines := []
var page := -1
var portrait: Texture2D
var frame: Texture2D

func _ready() -> void:
	super()
	read_sheets("ALLRESULT/ALLRESULT.BIN",[0,1,2,3])
	var id: int = after.last_result.mvp
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player_april_text.json"))
	var branches: Array = catalog.mvp.get(str(id),[])
	if not branches.is_empty():
		var count: int = before.members[id].mvp_count
		pages = branches[count if count < branches.size() else mini(1,branches.size()-1)]
		portrait = adv_texture(layout.actors[str(id)].body)
		frame = adv_texture("GYBC_00.BIN")
	media.emit([[63,29]])

func _process(delta: float) -> void:
	if intro >= INTRO_END: return
	intro += delta
	gain = clampf((60.0*intro-46.0)/239.0,0,1)
	if intro >= INTRO_END: _advance()
	queue_redraw()

func _advance() -> void:
	page += 1
	if page < pages.size():
		if pages[page][2]: lines.clear()
		lines.append(pages[page][0])
		media.emit([[65,pages[page][1]]])
	else: media.emit([])
	queue_redraw()

func _draw() -> void:
	begin_drawing()
	sprite(0,0,0,1024,768)
	for row in 5:
		var y := 39+138*int(row)
		if not before.classes.any(func(group): return group.group==row):
			draw_rect(Rect2(1,y,198,134),Color(0,0,0,0.63))
		for slot in 4:
			var assigned: bool = before.classes.any(func(group): return group.group==row and slot<group.students.size())
			if not assigned: draw_rect(Rect2(231+198*int(slot),y,198,134),Color(0,0,0,0.63))
	for group in before.classes:
		var y: int = 39+138*group.group
		if group.teacher == 101:
			sprite(2,8,y+3,76,72)
			sprite(2,14,y+78,64,16,228,0)
			sprite(0,123,y+10,36,12,0,904)
			sprite(0,123,y+45,36,12,0,1012)
			sprite(0,123,y+62,36,12,0,916+12*(7-int(ratings[group.group])))
		sprite(3,42,y+104,116,22)
		for slot in group.students.size():
			var id: int = group.students[slot]
			var x: int = 231+198*slot
			var old: Dictionary = before.members[id]
			var member: Dictionary = after.members[id]
			sprite(1,x+7,y+3,76,72,0,72*(id-1))
			sprite(1,x+13,y+78,64,16,304,16*(id-1))
			sprite(0,x+14,y+101,36,12,0,844+12*(int(JOBS.get(member.job,1))-1))
			_digits(x+86,y+102,int(lerpf(old.level_50,member.level_50,gain)),6,10,76,900)
			var change: Dictionary = after.last_result.changes.filter(func(r): return r.id==id).front()
			_digits(x+65,y+120,int(change.staged_total*gain),6,10,76,900,true)
			sprite(0,x+67,y+120,20,12,92,910)
			sprite(0,x+101,y+7,40,128,36,844)
			for k in 7:
				var improvement := floori((int(member.attributes[k])-int(old.attributes[k]))*gain)
				_digits(x+163,y+10+18*k,int(old.attributes[k])+improvement,12,16,76,884)
				if improvement:
					sprite(0,x+163,y+10+18*k,12,16,196,868)
					_digits(x+195,y+10+18*k,improvement,12,16,76,868)
	_digits(351,738,int(after.score*gain),16,24,76,844,true)
	if page >= 0 and page < pages.size() and portrait:
		var id: int = after.last_result.mvp
		draw_piece(portrait,Vector2.ZERO,Rect2(0,0,512,768))
		var face: Array = layout.actors[str(id)].face_at
		draw_piece(portrait,Vector2(face[0],face[1]),Rect2(0,768,128,128))
		var board: Dictionary = layout.boards[5]
		draw_rect(Rect2(22,611,470,140),Color(0.13,0.20,0.22,0.8))
		for p: Array in layout.pieces[int(board.style)]:
			draw_piece(frame,Vector2(board.frame[0]+p[0],board.frame[1]+p[1]),Rect2(p[2],p[3],p[4],p[5]))
		for i in lines.size(): write_text(Vector2(58,638+24*i),lines[i],19)
	draw_pointer()

func _digits(right: int,y: int,value: int,width: int,height: int,u: int,v: int,commas := false) -> void:
	var digits := str(value)
	for i in digits.length():
		if commas and i>0 and i%3==0:
			var separator := 7 if width==16 else 3
			right -= separator
			sprite(0,right,y,separator,height,237 if width==16 else 135,845 if width==16 else 900)
		right -= width
		sprite(0,right,y,width,height,u+int(digits[digits.length()-1-i])*width,v)

func _gui_input(event: InputEvent) -> void:
	_input_pointer(event)
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and CANVAS.has_point(pointer)
	var key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]
	if not click and not key: return
	accept_event()
	if intro < INTRO_END: return
	if page < pages.size(): _advance()
	elif click and Rect2(442,731,271,31).has_point(pointer):
		page = -1
		lines.clear()
		_advance()
	elif key or Rect2(737,731,272,31).has_point(pointer): scheduled.emit()
	queue_redraw()
