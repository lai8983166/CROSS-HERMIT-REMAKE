extends "res://ui/player_adv_canvas.gd"
## T0001 player controls. The campaign consumes the live sortie only after Results.
signal result_confirmed(session: RefCounted)
signal title_requested
const Sortie := preload("res://sim/school_sortie_session.gd")
const Field := preload("res://ui/player_first_battle_field.gd")
const Dialogue := preload("res://ui/player_tactical_dialogue.gd")
const UnitPanel := preload("res://ui/player_battle_unit_panel.gd")
const MINI := Rect2(796,617,172,128)
const BATTLEFIELD := Rect2(0,30,1024,570)
const CONTINUE := Rect2(360,707,326,39)
const ATTACK_MODE := Rect2(413,608,36,36)
const SLOT_X := [462,500,538,576,628,666,704,742]
const AI_HELP := [
	["攻勢A.I.","該角色會主動攻擊自己視野內出現的敵人。","只要所有角色的視野內還有敵人存在，就會持續追擊。","視野內沒有敵人時，該角色會停止在目前的位置上。"],
	["守勢A.I.","該角色會主動攻擊自己視野內出現的敵人。","但並不會離設定守勢的位置（基點）太遠。","視野內沒有敵人時，該角色會停止在目前的位置上。"],
	["定點A.I.","該角色會主動攻擊射程範圍內出現的敵人。","但不會離開當時設定為定點A.I.的位置。","當射程範圍內沒有敵人時，該角色會停止動作。"],
	["待命A.I.","該角色不會有任何動作。","就算遭受敵人攻擊，也不會有任何反擊動作。",""],
]
static var skill_names: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/school_purchase_names.json"))
var command_member := -1
var selected_members: Array[int] = []
var selecting := false
var drag_start := Vector2.ZERO
var drag_end := Vector2.ZERO
var held_buttons := 0
var edge_ticks := 0.0
var selected_slots := {}
var skill_modes := {}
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
	get_window().focus_exited.connect(cancel_pointer_gesture)
	get_window().mouse_exited.connect(cancel_pointer_gesture)


func cancel_pointer_gesture() -> void:
	selecting = false
	held_buttons = 0
	edge_ticks = 0
	pointer = Vector2(-1,-1)
	queue_redraw()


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
	var ids := [0,1,2,3,4,7,11,12,13,14,15,16,17,18,20,195,196,197,198,205,235,550,566,567,568,569,570]
	for member in session.controlled_units():
		var icon: int=30+member.character_id
		if icon not in ids:ids.append(icon)
		for skill: int in member.input.equipped_skills:
			if skill and 235+skill not in ids:ids.append(235+skill)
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
	# 43B460/43C700 subtract 0x400 and 0x238 from the map dimensions.
	var limit:=Vector2(session.field_width*32-1024,session.field_height*16-568)
	camera=point.clamp(Vector2.ZERO,limit).floor()
	field.origin=-camera
	field.queue_redraw()
	queue_redraw()


func mini_point(cell: Vector2i) -> Vector2:
	return MINI.position+((Vector2(cell)+Vector2(0.5,0.5))*MINI.size/Vector2(session.field_width,session.field_height)).floor()


func field_point(cell: Vector2i) -> Vector2:
	return BATTLEFIELD.position+Vector2(cell)*Vector2(32,16)+Vector2(16,8)-camera


func _select_members(ids: Array[int]) -> void:
	selected_members.assign(ids)
	command_member = -1 if ids.is_empty() else ids[0]
	if command_member >= 0:
		session.select(command_member)
	if ids.size() > 1:
		for id in ids: skill_modes.erase(id)
	field.selection_ids.assign(ids)
	_sync_range()


func _selection_rect() -> Rect2:
	return Rect2(drag_start,drag_end-drag_start).abs()


func _finish_selection(additive: bool) -> void:
	selecting = false
	var box := _selection_rect()
	var is_drag := drag_start != drag_end
	var hits: Array[int] = []
	var party := session.controlled_units()
	# 46EDA0 tries the roster first, including a box crossing its portraits.
	for i in party.size():
		var badge := Rect2(0,30+i*57,50,56)
		if party[i].source_state == 1 and party[i].limits.hp > 0 and box.intersects(badge,true):
			hits.append(party[i].instance_id)
	if hits.is_empty():
		if is_drag:
			for unit in party:
				if unit.source_state != 1 or unit.limits.hp <= 0: continue
				var body := field.hit_rect(unit)
				body.position += BATTLEFIELD.position
				if box.intersects(body,true):
					hits.append(unit.instance_id)
		else:
			var unit := field.pick_unit(drag_end-BATTLEFIELD.position)
			if unit.get("controllable",false): hits.append(unit.instance_id)
	if additive:
		var toggled: Array[int] = []
		for unit in party:
			var id: int = unit.instance_id
			if selected_members.has(id) != hits.has(id): toggled.append(id)
		_select_members(toggled)
	else:
		_select_members(hits)


func _sync_range() -> void:
	field.show_selection=command_member>=0 and stage in ["active","verdict","consuming"]
	field.skill_reach=-1
	if field.show_selection and skill_modes.get(command_member,false):
		var member:=session.find_unit(command_member)
		var skill: int=member.input.equipped_skills[selected_slots.get(command_member,0)]
		if skill>0 and skill!=20 and session.catalog.spells.rows.has(str(skill)):
			var row:=String(session.catalog.spells.rows[str(skill)]).hex_decode()
			field.skill_reach=mini(32,row[18]+int(member.input.attributes[2]*row[19]/100))
	field.queue_redraw()


func _slot_at(point: Vector2) -> int:
	for slot in SLOT_X.size():
		if Rect2(SLOT_X[slot],608,36,36).has_point(point):return slot
	return -1


func _strategy_at(point: Vector2) -> int:
	for mode in AI_HELP.size():
		if Rect2(SLOT_X[mode],649,36,36).has_point(point):return mode
	return -1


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
		if stage != "active": selecting = false
		_sync_range()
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
		_sync_range()
	queue_redraw()


func _process(delta: float) -> void:
	if stage == "active":
		_scroll_edges(delta)
	if stage in ["active","consuming"]:
		session.advance(delta)
		_sync()


func _scroll_edges(delta: float) -> void:
	if held_buttons != 0 or not CANVAS.has_point(pointer):
		edge_ticks = 0
		return
	# 43C920 uses the outermost pixel of the full client, including the HUD.
	# A smaller window can span more than one logical pixel per display pixel.
	var stretch := get_viewport().get_final_transform().get_scale()
	var factor := minf(size.x/1024.0,size.y/768.0)
	var edge := Vector2.ONE / (stretch * factor)
	var direction := Vector2(
		-1 if pointer.x < 1 else 1 if pointer.x >= 1024-ceilf(edge.x) else 0,
		-1 if pointer.y < 1 else 1 if pointer.y >= 768-ceilf(edge.y) else 0)
	if direction == Vector2.ZERO:
		edge_ticks = 0
		return
	edge_ticks += delta * 60.0
	var ticks := floori(edge_ticks)
	if ticks:
		edge_ticks -= ticks
		_set_camera(camera + direction * 16 * ticks)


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
	if event is InputEventMouseButton and not event.pressed and held_buttons == 0:
		return # Godot can deliver the captured release after a window/letterbox cancellation.
	# A release outside the OS client can also be reported only by the next
	# in-window motion. Its button mask describes the buttons still held.
	if event is InputEventMouseMotion:
		held_buttons &= event.button_mask
		if (held_buttons & MOUSE_BUTTON_MASK_LEFT) == 0: selecting = false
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
	if event is InputEventMouseMotion and selecting:
		drag_end = pointer.clamp(BATTLEFIELD.position,BATTLEFIELD.end-Vector2.ONE)
		accept_event()
		return
	if not event is InputEventMouseButton: return
	if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
		var mask: int = 1 << (event.button_index-1)
		if event.pressed: held_buttons |= mask
		else: held_buttons &= ~mask
	if not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and selecting:
			drag_end = pointer.clamp(BATTLEFIELD.position,BATTLEFIELD.end-Vector2.ONE)
			if stage == "active" and CANVAS.has_point(pointer): _finish_selection(event.ctrl_pressed)
			selecting = false
			accept_event()
			queue_redraw()
		return
	if not CANVAS.has_point(pointer): return
	if event.button_index==MOUSE_BUTTON_RIGHT and stage=="active" and BATTLEFIELD.has_point(pointer):
		_issue_order()
	elif event.button_index==MOUSE_BUTTON_LEFT:
		match stage:
			"active":
				if Rect2(0,0,101,30).has_point(pointer):stage="retreat"
				elif MINI.has_point(pointer):
					_set_camera((pointer-MINI.position)*Vector2(session.field_width*32,session.field_height*16)/MINI.size-BATTLEFIELD.size/2)
				elif BATTLEFIELD.has_point(pointer):
					drag_start = pointer
					drag_end = pointer
					selecting = true
				elif selected_members.size()==1 and ATTACK_MODE.has_point(pointer):
					skill_modes[command_member]=not skill_modes.get(command_member,false)
					_sync_range()
				elif selected_members.size()==1 and _slot_at(pointer)>=0:
					selected_slots[command_member]=_slot_at(pointer)
					_sync_range()
				elif _strategy_at(pointer)>=0:
					for id in selected_members: session.command_student_ai(id,_strategy_at(pointer))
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


func _issue_order() -> void:
	if selected_members.is_empty(): return
	var at := pointer-BATTLEFIELD.position
	var cell := Vector2i(((at+camera)/Vector2(32,16)).floor())
	var target := field.pick_unit(at)
	if selected_members.size()==1 and skill_modes.get(command_member,false):
		var member := session.find_unit(command_member)
		var skill: int = member.input.equipped_skills[selected_slots.get(command_member,0)]
		if skill==20: session.cast_aimed_skill(command_member,target.get("instance_id",-1),skill)
		else: session.cast_field_spell(command_member,cell,skill)
		return
	for id in selected_members:
		if not target.is_empty() and target.side==5:
			session.command_attack(id,target.instance_id)
		else:
			session.move_from_canvas(id,cell)


func _draw() -> void:
	if common.is_empty() or stage.is_empty():return
	var factor := minf(size.x/1024.0,size.y/768.0)
	draw_set_transform((size-CANVAS.size*factor)/2,0,Vector2.ONE*factor)
	if stage=="results":
		_draw_results()
	else:
		draw_texture(common[0],Vector2.ZERO)
		var inspected := _inspected_member()
		draw_texture(common[4 if inspected.is_empty() else 3],Vector2(0,600))
		if not inspected.is_empty(): UnitPanel.draw(self,inspected)
		draw_texture(common[1],Vector2(396,600))
		draw_texture(common[2],Vector2(794,600))
		_draw_commands()
		draw_texture_rect(field.texture,MINI,false)
		if field.miniature:draw_texture_rect(field.miniature,MINI,false)
		var map_dims:=Vector2(session.field_width*32,session.field_height*16)
		for member in session.controlled_units():
			draw_rect(Rect2(mini_point(member.cell)-Vector2.ONE,Vector2(3,3)),Color.GREEN)
		draw_rect(Rect2(MINI.position+camera/map_dims*MINI.size,BATTLEFIELD.size/map_dims*MINI.size),Color.WHITE,false,1)
		var clock:=session.elapsed/60
		write_text(Vector2(327,20),"--:--:-- / --:--:--",15)
		write_text(Vector2(558,20),"%02d:%02d:%02d" % [clock/3600,clock/60%60,clock%60],15)
		_draw_roster()
		if stage=="active" and selecting and drag_start!=drag_end:
			draw_rect(_selection_rect(),Color(1,1,1,0.5),false,1)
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


func _inspected_member() -> Dictionary:
	if stage != "active": return {}
	if BATTLEFIELD.has_point(pointer) and not selecting:
		var hovered := field.pick_unit(pointer-BATTLEFIELD.position)
		if hovered.get("controllable",false): return hovered
	if command_member < 0: return {}
	return session.find_unit(command_member)


func _draw_roster() -> void:
	var index:=0
	for member in session.controlled_units():
		var y:=30+index*57
		if y>=600:break
		draw_texture(common[30+member.character_id],Vector2(0,y))
		if selected_members.has(member.instance_id):
			draw_rect(Rect2(1,y+1,48,46),Color.GREEN,false,2)
		for n in 2:
			var key: String=["hp","mp"][n]
			var length: float=48.0*member.limits[key]/maxi(1,member.limits[key+"_max"])
			var rect:=Rect2(1,y+49+n*3,48,3)
			draw_rect(rect,Color.BLACK)
			draw_rect(Rect2(rect.position,Vector2(length,2)),Color.RED if n==0 else Color.LIME_GREEN)
		UnitPanel.clock(self,Vector2(54,y+32),member)
		index+=1


func _draw_commands() -> void:
	if command_member<0:return
	var member:=session.find_unit(command_member)
	var equipped: Array=member.input.equipped_skills
	var selected: int=selected_slots.get(command_member,0)
	if skill_modes.get(command_member,false):
		draw_texture(common[205],ATTACK_MODE.position)
	var mode: int=member.get("ai_strategy",2)
	draw_texture(common[195+mode],Vector2(SLOT_X[mode],649))
	for slot in equipped.size():
		var skill: int=equipped[slot]
		var at:=Vector2(SLOT_X[slot],608)
		var tint:=Color.WHITE if slot==selected else Color(0.5,0.5,0.5)
		var cost:=0
		if skill>0 and session.catalog.spells.rows.has(str(skill)):
			cost=String(session.catalog.spells.rows[str(skill)]).hex_decode().decode_u16(8)
			if member.limits.mp<cost:tint*=Color(1,0.5,0.5)
		draw_texture(common[235+skill],at,tint)
		if cost>0:write_text(at+Vector2(15,32),str(cost),12)
	var hovered:=_slot_at(pointer)
	if hovered>=0 and equipped[hovered]>0:
		write_text(Vector2(465,708),skill_names[equipped[hovered]-1],15)
	var hovered_mode:=_strategy_at(pointer)
	if hovered_mode>=0:
		for line in AI_HELP[hovered_mode].size():
			if not AI_HELP[hovered_mode][line].is_empty():
				write_text(Vector2(465,[708,729,743,757][line]),AI_HELP[hovered_mode][line],12)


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
