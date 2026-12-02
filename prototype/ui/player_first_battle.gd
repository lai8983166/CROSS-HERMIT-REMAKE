extends "res://ui/player_adv_canvas.gd"
## T0001 player controls. The campaign consumes the live sortie only after Results.
signal result_confirmed(session: RefCounted)
signal title_requested
const Sortie := preload("res://sim/school_sortie_session.gd")
const Field := preload("res://ui/player_first_battle_field.gd")
const Dialogue := preload("res://ui/player_tactical_dialogue.gd")
const MINI := Rect2(796,617,172,128)
const BATTLEFIELD := Rect2(0,30,1024,570)
const CONTINUE := Rect2(360,707,326,39)
var session := Sortie.new()
var stage := ""
var loot_preview: Callable
var result_loot: Array=[]
var field := Field.new()
var dialogue := Dialogue.new()
var audio := preload("res://ui/chapter_audio.gd").new()
var common := {}
var results := {}
var notice: Texture2D
var camera := Vector2(496,0)
var ending_pages: Array=[]
var ending_index := 0
var event_page := -1


func _ready() -> void:
	super()
	add_child(audio)
	field.show_behind_parent=true
	add_child(field)
	resized.connect(_layout_field)


func open(handoff: Dictionary, root: String) -> bool:
	if handoff.get("prepared",{}).get("adventure_id")!=1 or not session.open(handoff):return false
	data_root=root
	var path: String=data_root.path_join("TACTICS/SCRIPT/BIG5/T0001.BIN")
	if FileAccess.get_sha256(path)!=session.catalog.script_sha256:return false
	dialogue.program=FileAccess.get_file_as_bytes(path)
	dialogue.data_root=data_root
	add_child(dialogue)
	dialogue.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mouse_filter=Control.MOUSE_FILTER_STOP
	Atlas.use_software_cursor(self)
	var ids := [0,1,2,4,7,20,550,566,567,568,569,570]
	for member in session.controlled_units():
		var icon: int=30+member.character_id
		if icon not in ids:ids.append(icon)
	common=_sheets("TACTICS/COMMON.BIN",ids)
	results=_sheets("TACTICSRESULT/TACTICSRESULT.BIN",[0,1,2])
	notice=_sheets("TACTICS/TACTSTART/TACTSTART01.BIN",[0]).get(0)
	if common.is_empty() or results.is_empty() or not notice:return false
	field.texture=Atlas.load_tile(session.catalog.atlas)
	if not field.texture:return false
	field.session=session
	field.reveal()
	_layout_field()
	_set_camera(camera)
	_open_page()
	var tracks: Array=audio.catalog.scenes.get("1",[])
	if not tracks.is_empty():audio.request_music(int(tracks.pick_random()))
	grab_focus()
	return true


func _sheets(filename: String, ids: Array) -> Dictionary:
	var images:=Atlas.load_images(data_root.path_join(filename),ids)
	var out:={}
	for key in images:out[key]=ImageTexture.create_from_image(images[key])
	return out


func _layout_field() -> void:
	var factor := minf(size.x/1024.0,size.y/768.0)
	var start := (size-CANVAS.size*factor)/2.0
	field.scale=Vector2.ONE*factor
	field.position=start+BATTLEFIELD.position*factor
	field.size=BATTLEFIELD.size
	dialogue.scale=Vector2.ONE*factor
	dialogue.position=start
	dialogue.size=CANVAS.size


func _set_camera(point: Vector2) -> void:
	var limit:=Vector2(session.field_width*32,session.field_height*16)-BATTLEFIELD.size
	camera=point.clamp(Vector2.ZERO,limit).floor()
	field.origin=-camera
	field.queue_redraw()
	queue_redraw()


func mini_point(cell: Vector2i) -> Vector2:
	return MINI.position+((Vector2(cell)+Vector2(0.5,0.5))*MINI.size/Vector2(session.field_width,session.field_height)).floor()


func field_point(cell: Vector2i) -> Vector2:
	return BATTLEFIELD.position+Vector2(cell)*Vector2(32,16)+Vector2(16,8)-camera


func _open_page() -> void:
	stage="opening"
	var offset: int=session._opening_pages[session._opening_index][0].offset
	if offset>=0x53a and offset<0x754:
		_set_camera(Vector2(496,400))
	elif offset>=0x754:_set_camera(Vector2(496,15))
	dialogue.present(session,session._opening_pages,0,1,session._opening_index)
	dialogue.show()
	queue_redraw()


func _sync() -> void:
	var previous:=stage
	match session._ending_phase:
		"active":
			stage="active"
			if previous=="event":
				var member:=session.find_unit(session.selected_id)
				if not member.is_empty():_set_camera(session.position(member)-BATTLEFIELD.size/2)
			event_page=-1
			dialogue.hide()
		"event20":
			stage="event"
			if event_page!=session._event_index:
				event_page=session._event_index
				var sub:=session.one_mission.pending
				if event_page==0:
					if sub==25:_set_camera(Vector2(496,207))
					elif sub==26:
						var tower:=session.find_unit(1245 if session.find_unit(1245).side==0 else 1244)
						_set_camera(Vector2(tower.cell)*Vector2(32,16)+Vector2(16,8)-BATTLEFIELD.size/2)
					elif sub==27:
						var member:=session.find_unit(session.selected_id)
						if not member.is_empty():_set_camera(session.position(member)-BATTLEFIELD.size/2)
				var block:=1 if sub in [1,2] else 0
				dialogue.present(session,session._event_pages,block,sub,event_page)
			dialogue.show()
		"consuming":stage="consuming";dialogue.hide()
		"summary":
			if session._ending_outcome=="player_exit":
				stage="closed"
				title_requested.emit()
				return
			if stage not in ["ending","verdict","results","closed"]:
				ending_pages=session._pages(session.ending_sub)
				ending_index=0
				_ending_page()
	if is_inside_tree():
		field.reveal()
		field.queue_redraw()
		queue_redraw()


func _ending_page() -> void:
	if ending_index<ending_pages.size():
		stage="ending"
		dialogue.present(session,ending_pages,0,session.ending_sub,ending_index)
		dialogue.show()
	else:
		stage="verdict"
		dialogue.hide()
	queue_redraw()


func _process(delta: float) -> void:
	if stage in ["active","consuming"]:
		session.advance(delta)
		_sync()


func _confirm() -> void:
	match stage:
		"opening":
			if session.advance_opening(true):
				if session._ending_phase=="opening":_open_page()
				else:
					stage="notice"
					dialogue.hide()
					_set_camera(Vector2(496,15))
		"notice":_sync()
		"event":session.advance_event();_sync()
		"ending":ending_index+=1;_ending_page()
		"verdict":
			stage="results"
			if loot_preview.is_valid():
				result_loot=loot_preview.call(session)
		"results":
			stage="closed"
			result_confirmed.emit(session)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer=logical_point(event.position)
		queue_redraw()
	if stage.is_empty() or stage=="closed":return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if stage=="active":stage="retreat"
				elif stage=="retreat":stage="active"
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
				if stage=="active":session.paused=not session.paused
				elif stage!="retreat":_confirm()
			_:return
		accept_event()
		queue_redraw()
		return
	if not event is InputEventMouseButton or not event.pressed or not CANVAS.has_point(pointer):return
	if event.button_index==MOUSE_BUTTON_RIGHT and stage=="active" and BATTLEFIELD.has_point(pointer):
		var cell:=Vector2i(((pointer-BATTLEFIELD.position+camera)/Vector2(32,16)).floor())
		session.move_from_canvas(session.selected_id,cell)
	elif event.button_index==MOUSE_BUTTON_LEFT:
		match stage:
			"active":
				if Rect2(0,0,101,30).has_point(pointer):stage="retreat"
				elif MINI.has_point(pointer):
					_set_camera((pointer-MINI.position)*Vector2(session.field_width*32,session.field_height*16)/MINI.size-BATTLEFIELD.size/2)
				elif pointer.x<50 and BATTLEFIELD.has_point(pointer):
					var row:=floori((pointer.y-30)/58.0)
					var party:=session.controlled_units()
					if row<party.size() and fmod(pointer.y-30,58.0)<55:session.select(party[row].instance_id)
			"retreat":
				if Rect2(517,376,102,28).has_point(pointer):
					session.request_return()
					_sync()
				elif Rect2(404,376,103,28).has_point(pointer):stage="active"
			"results":
				if CONTINUE.has_point(pointer):_confirm()
			"verdict":
				if BATTLEFIELD.has_point(pointer):_confirm()
			_:_confirm()
	else:return
	accept_event()
	queue_redraw()


func _draw() -> void:
	if common.is_empty() or stage.is_empty():return
	var factor := minf(size.x/1024.0,size.y/768.0)
	draw_set_transform((size-CANVAS.size*factor)/2,0,Vector2.ONE*factor)
	if stage=="results":
		_draw_results()
	else:
		draw_texture(common[0],Vector2.ZERO)
		draw_texture(common[4],Vector2(0,600))
		draw_texture(common[1],Vector2(396,600))
		draw_texture(common[2],Vector2(794,600))
		draw_texture_rect(field.texture,MINI,false)
		if field.miniature:draw_texture_rect(field.miniature,MINI,false)
		var map_dims:=Vector2(session.field_width*32,session.field_height*16)
		for member in session.controlled_units():
			draw_rect(Rect2(mini_point(member.cell)-Vector2.ONE,Vector2(3,3)),Color.GREEN)
		draw_rect(Rect2(MINI.position+camera/map_dims*MINI.size,BATTLEFIELD.size/map_dims*MINI.size),Color.WHITE,false,1)
		var clock:=session.elapsed/60
		write_text(Vector2(558,20),"%02d:%02d:%02d" % [clock/3600,clock/60%60,clock%60],15)
		_draw_roster()
		if stage in ["opening","event","ending","notice"]:
			draw_rect(CANVAS,Color(0,0,0,0.48))
		if stage=="notice":draw_texture(notice,Vector2(256,80))
		elif stage=="verdict":
			var banner: Texture2D=common[565+session._terminal_choice.tactical_result_selector]
			draw_texture(banner,Vector2(512,310)-banner.get_size()/2)
		elif stage=="retreat":
			draw_rect(CANVAS,Color(0,0,0,0.45))
			draw_piece(common[7],Vector2(377,324),Rect2(0,0,270,90))
	if CANVAS.has_point(pointer) and not dialogue.visible:draw_texture(common[550],pointer)


func _draw_roster() -> void:
	var index:=0
	for member in session.controlled_units():
		var y:=30+index*58
		if y>=600:break
		draw_texture(common[30+member.character_id],Vector2(0,y))
		if member.instance_id==session.selected_id:
			draw_rect(Rect2(0,y,50,50),Color.GREEN,false,1)
		for n in 2:
			var key: String=["hp","mp"][n]
			var length: float=48.0*member.limits[key]/maxi(1,member.limits[key+"_max"])
			var rect:=Rect2(1,y+50+n*3,48,3)
			draw_rect(rect,Color.BLACK)
			draw_rect(Rect2(rect.position,Vector2(length,2)),Color.RED if n==0 else Color.LIME_GREEN)
		index+=1


# 4BB520 spaces digit cells independently of their atlas extents. Mode bits
# suppress leading zeroes (1), reserve comma slots (2), and right-align (4).
const DIGITS := [Rect2(420,768,18,24),Rect2(618,768,14,20),Rect2(772,768,12,18)]
const COMMAS := [Rect2(604,769,8,20),Rect2(762,769,6,16),Rect2(893,769,6,15)]

func _digits(value: int, point: Vector2, face: int, columns: int, mode: int, color_row := 0) -> void:
	var digit: Rect2=DIGITS[face]
	var comma: Rect2=COMMAS[face]
	var advance: int=[14,11,9][face]
	var comma_step:=4
	var space:=columns*advance-1
	if mode&2:space+=(columns/3)*comma_step
	var x:=point.x-space if mode&4 else point.x
	var text:=str(value).pad_zeros(columns)
	var writing:=not bool(mode&1)
	for i in columns:
		var number:=text.unicode_at(i)-48
		writing=writing or number!=0 or i==columns-1
		if writing:
			draw_piece(results[1],Vector2(x,point.y),Rect2(digit.position+Vector2(digit.size.x*number,color_row),digit.size))
		x+=advance
		if i+1<columns and (columns-i-1)%3==0 and writing and mode&2:
			draw_piece(results[1],Vector2(x,point.y),Rect2(comma.position+Vector2(0,color_row),comma.size))
			x+=comma_step


func _draw_results() -> void:
	draw_rect(CANVAS,Color.BLACK)
	draw_piece(results[1],Vector2.ZERO,Rect2(0,0,1024,768))
	var score: Dictionary=session.native_score
	var facts:=session.result_inputs()
	# 4BAE30 consumes the presentation rows at 61C320..61C410.
	draw_piece(results[1],Vector2(268,87),Rect2(0,806+score.grade_index*28,250,28))
	draw_piece(results[1],Vector2(346,119),Rect2(324,768+score.time_display*28,96,28))
	draw_piece(results[1],Vector2(323,148),Rect2(0,946+score.unit_display*24,142,24))
	var tallies:=[0,0,0]
	for i in facts.units.size():
		var member: Dictionary=facts.units[i]
		var index:=int(member.character_id)-1
		var x: int=559+i%4*102
		var y: int=74+i/4*126
		draw_piece(results[2],Vector2(x+17,y+18),Rect2((index/13)*64,(index%13)*78,64,78))
		draw_piece(results[2],Vector2(x+17,y+2),Rect2(256,index*16,64,16))
		draw_piece(results[1],Vector2(x+32,y+20),Rect2(904,784,12,18))
		_digits(member.count_field_aa,Vector2(x+32,y+20),2,3,7,16)
		_digits(member.contribution_field_ac,Vector2(x+39,y+20),2,5,3,16)
		_digits(member.status_field_ae,Vector2(x+95,y+74),2,3,7,32)
		_digits(score.characters[i].staged_total,Vector2(x+96,y+100),2,9,7)
		tallies[0]+=int(member.count_field_aa)
		tallies[1]+=int(member.contribution_field_ac)
		tallies[2]+=int(member.status_field_ae)
	for i in range(facts.units.size(),20):
		draw_rect(Rect2(560+i%4*102,74+i/4*126,97,118),Color(0,0,0,0.62))
	_digits(score.total_delta,Vector2(455,198),0,9,7)
	_digits(score.total_after,Vector2(444,230),1,9,7)
	_digits(session.departure.initial_total,Vector2(444,258),1,9,7)
	_digits(facts.units.size(),Vector2(400,306),0,2,5)
	_digits(tallies[0],Vector2(371,340),1,4,5,20)
	_digits(tallies[1],Vector2(400,340),1,8,1,20)
	_digits(tallies[2],Vector2(400,368),1,4,5,40)
	for row in result_loot.size():
		for col in result_loot[row].size():
			var item:=int(result_loot[row][col])-1
			if item>=0:draw_piece(results[0],Vector2(171+col*36,445+row*36),Rect2((item%12)*36,(item/12)*36,36,36))
