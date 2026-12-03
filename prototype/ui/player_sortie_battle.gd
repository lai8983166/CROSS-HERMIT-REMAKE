extends "res://ui/player_adv_canvas.gd"
## Campaign input, field rendering and mission lifecycle share the live sortie session.
signal result_confirmed(session: RefCounted)
signal closed
signal title_requested
const Combat := preload("res://sim/school_combat_session.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")
const Field := preload("res://ui/player_first_battle_field.gd")
const Objectives := preload("res://ui/sortie_map_objectives.gd")
const Record := preload("res://sim/school_battle_record.gd")
const DESCEND := Rect2(360,645,326,44)
const UnitPanel := preload("res://ui/player_battle_unit_panel.gd")
const MINI := Rect2(796,617,172,128)
const BATTLEFIELD := Rect2(0,30,1024,570)
const CONTINUE := Rect2(360,707,326,39)
const ATTACK_MODE := Rect2(413,608,36,36)
const SLOT_X := [462,500,538,576,628,666,704,742]
static var battle_help: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sortie_help.json"))
var time_budget := -1
var command_member := -1
var selected_members: Array[int] = []
var selecting := false
var drag_start := Vector2.ZERO
var drag_end := Vector2.ZERO
var held_buttons := 0
var skill_button_held := false
var edge_ticks := 0.0
var selected_slots := {}
var skill_modes := {}
var session: Combat = Sortie.new()
var stage := ""
var loot_preview: Callable
var result_loot: Array=[]
var field := Field.new()
var objective_menu: MenuButton
var dialogue: Control
var effects_audio := preload("res://ui/sortie_sounds.gd").new()
var audio := preload("res://ui/tactical_audio.gd").new()
var common := {}
var shaded_faces := {}
var results := {}
var result_slots := PackedInt32Array()
var notice: Texture2D
var camera := Vector2.ZERO
var has_left := false
var retreat_from := "active"
var ending_pages: Array=[]
var ending_index := 0
var event_page := -1


func _ready() -> void:
	super()
	add_child(audio)
	add_child(effects_audio)
	field.show_behind_parent=true
	add_child(field)
	objective_menu = _create_objective_menu()
	if objective_menu:
		add_child(objective_menu)
		objective_menu.hide()
	resized.connect(_layout_field)
	get_window().focus_exited.connect(cancel_pointer_gesture)
	get_window().mouse_exited.connect(cancel_pointer_gesture)


func cancel_pointer_gesture() -> void:
	selecting = false
	held_buttons = 0
	skill_button_held = false
	edge_ticks = 0
	pointer = Vector2(-1,-1)
	queue_redraw()


func _create_objective_menu() -> MenuButton:
	var button := MenuButton.new()
	button.text = "定位目標"
	button.focus_mode = Control.FOCUS_NONE
	button.flat = true
	button.add_theme_font_override("font",font)
	button.add_theme_font_size_override("font_size",16)
	button.about_to_popup.connect(func():
		var menu := button.get_popup()
		menu.clear()
		Objectives.populate(session,menu,{}))
	button.get_popup().id_pressed.connect(func(id: int):
		var world := Objectives.position(session,id)
		if world.is_finite(): _set_camera(world-BATTLEFIELD.size/2))
	return button


func _create_dialogue() -> Control:
	var page := Label.new()
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	page.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_theme_font_override("font",font)
	page.add_theme_font_size_override("font_size",22)
	page.add_theme_constant_override("outline_size",4)
	return page


func open(handoff: Dictionary, root: String) -> bool:
	var next := Sortie.new()
	if not next.open(handoff): return false
	data_root = root
	if not _mount_field(next):
		next.close()
		return false
	return true


func _load_mission(next: Combat) -> bool:
	if next is Sortie and next.departure.has("native_sha256"):
		results = _sheets("TACTICSRESULT/TACTICSRESULT.BIN",[0,1,2])
		return results.size()==3
	return true


func _mount_field(next: Combat) -> bool:
	var path: String = next.catalog.atlas
	if FileAccess.get_sha256(path) != next.catalog.atlas_sha256: return false
	var map := Atlas.load_tile(path)
	if not map or map.get_size() != Vector2(next.field_width*32,next.field_height*16): return false
	var overrides = Field.skin_overrides_for(next)
	if not overrides is Dictionary or not field.load_masks(data_root) or not field.load_selection_frames(data_root) or not field.light.configure(data_root): return false
	if not dialogue:
		dialogue = _create_dialogue()
		dialogue.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dialogue)
		dialogue.hide()
	var ids := [0,1,2,3,4,7,11,12,13,14,15,16,17,18,20,180,195,196,197,198,205,235,550,566,567,568,569,570]
	for member in next.units + next.reserves.values():
		if member.character_id in range(1,46) and 30+member.character_id not in ids:
			ids.append(30+member.character_id)
		for skill: int in member.get("input",{}).get("equipped_skills",[]):
			if skill > 0 and 235+skill not in ids: ids.append(235+skill)
	var sheets := _sheets("TACTICS/COMMON.BIN",ids)
	var card := _sheets("TACTICS/TACTSTART/TACTSTART%02d.BIN" % next.scene_id,[0])
	if sheets.is_empty() or card.is_empty() or not _load_mission(next): return false
	if session != next and session.ready: session.close()
	if session is Sortie and session.personal_skill_released.is_connected(_on_skill_released):
		session.personal_skill_released.disconnect(_on_skill_released)
	effects_audio.close()
	session = next
	time_budget = session.remaining_ticks
	if session is Sortie:
		var config := String(session.catalog.get("configuration_hex","")).hex_decode()
		if config.size() > 16:
			time_budget = -1 if config[16] == 255 else config[16] * 3600
		session.personal_skill_released.connect(_on_skill_released)
	common = sheets
	field.combat_sheet=sheets[180]
	notice = card[0]
	field.clear_ground_feedback()
	field.session = next
	field.texture = map
	field.skin_overrides = overrides
	field.sprites.clear()
	field.seen.clear()
	field.visible_cells.clear()
	field.observers.clear()
	field.miniature = null
	field.reveal()
	held_buttons = 0
	skill_button_held = false
	selecting = false
	event_page = -1
	ending_index = 0
	ending_pages.clear()
	result_loot.clear()
	selected_slots.clear()
	skill_modes.clear()
	has_left = false
	_select_members([])
	_layout_field()
	_set_camera(_initial_camera())
	mouse_filter = Control.MOUSE_FILTER_STOP
	Atlas.use_software_cursor(self)
	audio.data_root = data_root
	if session is Sortie:
		effects_audio.mount(field, data_root)
	_start_mission_audio()
	if session._ending_phase == "opening":
		_open_page()
	else:
		_show_notice()
	show()
	grab_focus()
	queue_redraw()
	return true


func _start_mission_audio() -> void:
	audio.start_session(session,session.scene_id)


func _physics_process(delta: float) -> void:
	if visible and stage == "active": audio.advance_voices(delta)


func _initial_camera() -> Vector2:
	var origin: Array = session.catalog.origin
	return Vector2(origin[0]*32+16,origin[1]*16+8)-BATTLEFIELD.size/2


func _show_notice() -> void:
	stage = "notice"
	dialogue.hide()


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
	if objective_menu:
		objective_menu.scale = Vector2.ONE*factor
		objective_menu.position = start+Vector2(839,0)*factor
		objective_menu.size = Vector2(160,30)
	if not dialogue: return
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
	if command_member >= 0 and session.select(command_member):
		audio.selected(session.find_unit(command_member))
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
		var badge := Rect2(_roster_position(i),Vector2(50,56))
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


func _on_skill_released(id: int, _skill: int) -> void:
	skill_modes.erase(id)
	if command_member==id:
		_sync_range()
		queue_redraw()


func _sync_range() -> void:
	field.show_selection=command_member>=0 and stage in ["active","verdict","consuming"]
	field.skill_reach=-1
	if field.show_selection and skill_modes.get(command_member,false):
		var member:=session.find_unit(command_member)
		var skill := _selected_skill(member)
		if skill>0 and session is Sortie:
			field.skill_reach = session.skill_reach(command_member,skill)
	field.queue_redraw()


func _slot_at(point: Vector2) -> int:
	for slot in SLOT_X.size():
		if Rect2(SLOT_X[slot],608,36,36).has_point(point):return slot
	return -1


func _strategy_at(point: Vector2) -> int:
	for mode in 4:
		if Rect2(SLOT_X[mode],649,36,36).has_point(point):return mode
	return -1


func _show_page(page: Array) -> void:
	(dialogue as Label).text = "
".join(page.map(func(line): return str(line.text)))
	dialogue.show()


func _open_page() -> void:
	stage = "opening"
	_show_page(session.opening_snapshot().page)


func _event_page() -> void:
	_show_page(session._event_pages[event_page])


func _present_ending() -> void:
	_show_page(ending_pages[ending_index])


func _retreated() -> void:
	_leave()


func _sync() -> void:
	var previous:=stage
	match session._ending_phase:
		"active":
			stage="active"
			if previous=="event":
				var member:=session.find_unit(session.selected_id)
				if not member.is_empty():_set_camera(session.position(member)-BATTLEFIELD.size/2)
			if not selected_members.is_empty():
				var remaining: Array[int] = []
				for id in selected_members:
					var unit := session.find_unit(id)
					if unit.get("controllable",false) and unit.source_state == 1 and unit.limits.hp > 0:
						remaining.append(id)
				if remaining.size() != selected_members.size(): _select_members(remaining)
			event_page=-1
			dialogue.hide()
		"event20":
			stage="event"
			if event_page!=session._event_index:
				event_page=session._event_index
				_event_page()
		"consuming":stage="consuming";dialogue.hide()
		"summary":
			_show_summary()
			if stage == "closed": return
	if is_inside_tree():
		if objective_menu: objective_menu.visible = (stage == "active")
		if stage != "active": selecting = false
		_sync_range()
		field.advance_ground_feedback()
		field.reveal()
		field.queue_redraw()
		queue_redraw()


func _show_summary() -> void:
	if session._ending_outcome == "player_exit":
		_retreated()
	elif stage not in ["ending","verdict","results","closed"]:
		ending_pages = session.ending_snapshot().text
		ending_index = 0
		_ending_page()


func _ending_page() -> void:
	if ending_index<ending_pages.size():
		stage="ending"
		_present_ending()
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
					_show_notice()
		"notice":_sync()
		"event":session.advance_event();_sync()
		"ending":ending_index+=1;_ending_page()
		"verdict":
			stage="results"
			if loot_preview.is_valid():
				result_loot=loot_preview.call(session)
		"results":
			stage="closed"
			if session.ending_sub >= 0 and not session._trace_overflow and session._trace_clock <= Record.MAX_SORTIE_TICKS:
				result_confirmed.emit(session)
			else: _leave()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed and held_buttons == 0:
		return # Godot can deliver the captured release after a window/letterbox cancellation.
	# A release outside the OS client can also be reported only by the next
	# in-window motion. Its button mask describes the buttons still held.
	if event is InputEventMouseMotion:
		held_buttons &= event.button_mask
		if (held_buttons & MOUSE_BUTTON_MASK_LEFT) == 0:
			selecting = false
			skill_button_held = false
	if event is InputEventMouse:
		pointer=logical_point(event.position)
		queue_redraw()
	if stage.is_empty() or stage=="closed":return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if _can_retreat(): _offer_retreat()
				elif stage=="retreat": _cancel_retreat()
			KEY_S:
				if stage != "active": return
				for id in selected_members: session.stop(id)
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
		if event.button_index == MOUSE_BUTTON_LEFT and skill_button_held:
			skill_button_held = false
			if stage=="active" and (ATTACK_MODE.has_point(pointer) or _slot_at(pointer)>=0):
				_click_commands(pointer)
			accept_event()
			queue_redraw()
			return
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
				if Rect2(0,0,101,30).has_point(pointer): _offer_retreat()
				elif MINI.has_point(pointer):
					_set_camera((pointer-MINI.position)*Vector2(session.field_width*32,session.field_height*16)/MINI.size-BATTLEFIELD.size/2)
				elif BATTLEFIELD.has_point(pointer):
					drag_start = pointer
					drag_end = pointer
					selecting = true
				elif session is Sortie and selected_members.size()==1 and (ATTACK_MODE.has_point(pointer) or _slot_at(pointer)>=0):
					skill_button_held = true
					var slot := _slot_at(pointer)
					var skills: Array = session.find_unit(command_member).get("input",{}).get("equipped_skills",[])
					if event.double_click and slot>=0 and slot<skills.size() and skills[slot]>0:
						selected_slots[command_member]=slot
						skill_modes[command_member]=true
						_sync_range()
				else: _click_commands(pointer)
			"retreat":
				if Rect2(517,376,102,28).has_point(pointer):
					session.request_return()
					_sync()
				elif Rect2(404,376,103,28).has_point(pointer): _cancel_retreat()
			"results":
				if DESCEND.has_point(pointer) and session is Sortie and session.can_descend(): _descend()
				elif CONTINUE.has_point(pointer):_confirm()
			"verdict":
				if BATTLEFIELD.has_point(pointer):_confirm()
			_:_confirm()
	else:return
	accept_event()
	queue_redraw()


func _click_commands(at: Vector2) -> void:
	if selected_members.size()==1 and ATTACK_MODE.has_point(at):
		skill_modes[command_member]=not skill_modes.get(command_member,false)
		_sync_range()
	elif selected_members.size()==1 and _slot_at(at)>=0:
		selected_slots[command_member]=_slot_at(at)
		_sync_range()
	elif _strategy_at(at)>=0:
		for id in selected_members: session.command_student_ai(id,_strategy_at(at))


func _issue_order() -> void:
	# 43B7B0 clears the entire battlefield request on the edge-scroll pixels.
	if pointer.x<1 or pointer.x>=1023: return
	var at := pointer-BATTLEFIELD.position
	var cell := Vector2i(((at+camera)/Vector2(32,16)).floor())
	var target := field.pick_unit(at)
	# 472960 consumes the ground cursor request after the unit-order pass.
	if target.is_empty() and not session.paused and session.inside(cell):
		field.start_ground_feedback(cell)
	if selected_members.is_empty(): return
	if selected_members.size()==1 and skill_modes.get(command_member,false):
		var member := session.find_unit(command_member)
		var skill := _selected_skill(member)
		if not session is Sortie or not session.can_cast_spell(command_member,skill): return
		if Sortie.skill_targets_unit(skill):
			session.cast_aimed_skill(command_member,target.get("instance_id",-1),skill)
		else:
			session.cast_field_spell(command_member,cell,skill)
		return
	for id in selected_members:
		if not target.is_empty() and session._admitted(session.find_unit(id),target):
			session.command_attack(id,target.instance_id)
		else:
			session.move_from_canvas(id,cell)



func _descend() -> bool:
	var next = session.next_floor()
	if next == null: return false
	if not _mount_field(next):
		next.close()
		return false
	return true


func _offer_retreat() -> void:
	retreat_from = stage
	if objective_menu: objective_menu.hide()
	stage = "retreat"
	dialogue.hide()


func _cancel_retreat() -> void:
	stage = retreat_from
	if objective_menu: objective_menu.visible = (stage == "active")
	if stage in ["opening","event"]: dialogue.show()


func _can_retreat() -> bool:
	return stage in ["active","opening","notice","event"]


func _leave() -> void:
	if has_left: return
	has_left = true
	stage = "closed"
	effects_audio.close()
	cancel_pointer_gesture()
	audio.stop_all()
	if dialogue: dialogue.hide()
	field.clear_ground_feedback()
	field.session = null
	field.texture = null
	field.miniature = null
	field.sprites.clear()
	field.skin_overrides.clear()
	field.seen.clear()
	field.visible_cells.clear()
	shaded_faces.clear()
	common.clear()
	results.clear()
	notice = null
	session.close()
	hide()
	closed.emit()


func _spell_rows() -> Dictionary:
	return session.catalog.get("spells",{}).get("rows",{})


func _selected_skill(member: Dictionary) -> int:
	var slots: Array = member.get("input",{}).get("equipped_skills",[])
	var slot: int = selected_slots.get(command_member,0)
	return slots[slot] if slot < slots.size() else 0


func battle_ticks() -> int:
	# The simulation advances two original ticks per step. Include the
	# intervening display tick so the countdown changes on the first tick.
	return session.elapsed + (field.animation_clock() % 2)


func _roster_position(index: int) -> Vector2:
	return Vector2(100*(index/10),30+57*(index%10))


func _draw() -> void:
	if common.is_empty() or stage in ["","closed"]:return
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
		_draw_help(inspected)
		draw_texture_rect(field.texture,MINI,false)
		if field.miniature:draw_texture_rect(field.miniature,MINI,false)
		var map_dims:=Vector2(session.field_width*32,session.field_height*16)
		for member in session.controlled_units():
			if member.source_state != 1 or member.limits.hp <= 0: continue
			draw_rect(Rect2(mini_point(member.cell)-Vector2.ONE,Vector2(3,3)),Color.GREEN)
		draw_rect(Rect2(MINI.position+camera/map_dims*MINI.size,BATTLEFIELD.size/map_dims*MINI.size),Color.WHITE,false,1)
		var ticks := battle_ticks()
		UnitPanel.battle_clock(self,328,-1 if time_budget < 0 else maxi(0,time_budget-ticks))
		draw_piece(common[20],Vector2(388,6),Rect2(48,24,8,14))
		UnitPanel.battle_clock(self,398,time_budget)
		UnitPanel.battle_clock(self,560,ticks)
		_draw_roster()
		if stage=="active" and session.paused: write_text(Vector2(456,55),"暫停",20,HORIZONTAL_ALIGNMENT_CENTER,112)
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
		var party := session.controlled_units()
		for i in party.size():
			if Rect2(_roster_position(i),Vector2(50,56)).has_point(pointer): return party[i]
		var hovered := field.pick_unit(pointer-BATTLEFIELD.position)
		if not hovered.is_empty(): return hovered
	if command_member < 0: return {}
	return session.find_unit(command_member)


func _roster_face(face: Texture2D, state: int, selected: bool) -> Texture2D:
	# 46DB20 adds colour. Selected pixels increase by 32 even in shadows.
	var offset := Vector3i.ZERO
	match state:
		0,2: offset = Vector3i.ONE * (-64 if selected else -128)
		1: offset = Vector3i.ONE * 32 if selected else Vector3i.ZERO
		3: offset = Vector3i(0,-256,-256)
		4: offset = Vector3i(-128,-256,-256)
	if offset == Vector3i.ZERO: return face
	if not shaded_faces.has(face): shaded_faces[face] = {}
	if not shaded_faces[face].has(offset):
		var image := face.get_image()
		var shift := Color(offset.x/255.0,offset.y/255.0,offset.z/255.0,0)
		for y in image.get_height():
			for x in image.get_width():
				image.set_pixel(x,y,(image.get_pixel(x,y)+shift).clamp())
		shaded_faces[face][offset] = ImageTexture.create_from_image(image)
	return shaded_faces[face][offset]


func _roster_group(id: int) -> int:
	# The native school seats also determine which group lists contain a
	# student. Older prepared departures carry the assignment on the round.
	var seat := result_slots.find(id)
	if seat >= 0: return seat / 4
	if session is Sortie:
		var rounds: Array = session.departure.get("prepared",{}).get("rounds",[])
		if not rounds.is_empty():
			var index: int = rounds[0].student_ids.find(id)
			var groups: Array = rounds[0].get("student_groups",[])
			if index >= 0 and index < groups.size(): return groups[index]
	return -1


func _draw_roster() -> void:
	var index:=0
	for member in session.controlled_units():
		var at := _roster_position(index)
		var state: int = member.source_state
		var selected := selected_members.has(member.instance_id) and state in [0,1,2]
		if common.has(30+member.character_id) and member.character_id in range(1,46):
			var face: Texture2D = common[30+member.character_id]
			draw_texture(_roster_face(face,state,selected),at)
		else:
			draw_rect(Rect2(at,Vector2(50,48)),Color(0.08,0.1,0.12,0.9))
			field.draw_unit_pose(self,member,at+Vector2(25,47),"idle",member.facing,field.animation_clock())
		if selected:
			draw_rect(Rect2(at+Vector2.ONE,Vector2(48,46)),Color.GREEN if state==1 else Color.YELLOW,false,2)
		draw_rect(Rect2(at+Vector2(0,48),Vector2(50,9)),Color8(32,32,32))
		for n in 2:
			var key: String=["hp","mp"][n]
			var length := Sortie._counter_pixels(member.limits[key],member.limits[key+"_max"],48)
			draw_rect(Rect2(at+Vector2(1,49+n*3),Vector2(length,2)),Color.RED if n==0 else Color.GREEN)
		if session is Sortie:
			var width: int = session.cast_width(member.instance_id,field.animation_clock()%2,48)
			if width > 0: draw_rect(Rect2(at+Vector2(1,55),Vector2(width,1)),Color.CYAN)
		var group := _roster_group(member.character_id)
		if group in range(10):
			draw_piece(common[20],at+Vector2(40,32),Rect2(8*(group%5),24+16*(group/5),8,14))
		if member.has("input"): UnitPanel.clock(self,at+Vector2(54,32),member)
		index+=1


func _draw_commands() -> void:
	if command_member<0:return
	var member:=session.find_unit(command_member)
	var equipped: Array=member.get("input",{}).get("equipped_skills",[])
	var selected: int=selected_slots.get(command_member,0)
	if skill_modes.get(command_member,false):
		draw_texture(common[205],ATTACK_MODE.position)
	var strategy_enabled: bool = session is Sortie and session.can_command_student_ai(command_member)
	if strategy_enabled:
		var mode: int = member.get("ai_strategy",2)
		draw_texture(common[195+mode],Vector2(SLOT_X[mode],649))
	for slot in equipped.size():
		var skill: int=equipped[slot]
		var at:=Vector2(SLOT_X[slot],608)
		var tint:=Color.WHITE if slot==selected else Color(0.5,0.5,0.5)
		var cost:=0
		if skill>0 and _spell_rows().has(str(skill)):
			cost=String(_spell_rows()[str(skill)]).hex_decode().decode_u16(8)
			if member.limits.mp<cost:tint*=Color(1,0.5,0.5)
		draw_texture(common[235+skill],at,tint)
		if cost>0:write_text(at+Vector2(15,32),str(cost),12)


func _help_lines(inspected: Dictionary) -> Array:
	if stage != "active" or pointer.y < 600: return []
	if pointer.x < 396:
		if inspected.is_empty(): return []
		for index in battle_help.stats.size():
			if index == 15: continue # 49C560 skips this field.
			var stat: Dictionary = battle_help.stats[index]
			var r: Array = stat.rect
			if Rect2(r[0],r[1],r[2],r[3]).has_point(pointer): return stat.lines
		return []
	for index in battle_help.controls.size():
		var at: Array = battle_help.controls[index]
		if not Rect2(at[0],at[1],36,36).has_point(pointer): continue
		if index in range(4,12):
			var equipped: Array = inspected.get("input",{}).get("equipped_skills",[])
			var slot: int = index - 4
			if slot >= equipped.size(): return []
			var skill: int = equipped[slot]
			return battle_help.skills[skill] if skill > 0 and skill < battle_help.skills.size() else []
		if index == 0 and skill_modes.get(command_member,false):
			return battle_help.commands[20]
		return battle_help.commands[index]
	return []


func _draw_help(inspected: Dictionary) -> void:
	var lines := _help_lines(inspected)
	for i in lines.size():
		if not lines[i].is_empty():
			UnitPanel.draw_help_line(self,Vector2(466,[708,729,743,757][i]),lines[i])


func _draw_results() -> void:
	if not results.is_empty() and session.native_score.get("supported",false) and result_slots.size()==20:
		preload("res://ui/sortie_result_sheet.gd").draw(self)
		if session.can_descend():
			draw_rect(DESCEND,Color(0.22,0.26,0.32))
			write_text(DESCEND.position+Vector2(0,30),"進入下一層",19,HORIZONTAL_ALIGNMENT_CENTER,DESCEND.size.x)
		return
	var summary: Dictionary = session.ending_snapshot().summary
	draw_rect(CANVAS,Color(0.05,0.07,0.1,0.97))
	write_text(Vector2(192,212),"戰鬥結果",32,HORIZONTAL_ALIGNMENT_CENTER,640)
	write_text(Vector2(192,294),"任務 %d　　評價 %s" % [session.scene_id,
		summary.terminal_choice.get("tactical_result_selector","—")],23,HORIZONTAL_ALIGNMENT_CENTER,640)
	write_text(Vector2(192,356),"擊破 %d　　生存 %d / %d" % [summary.defeated_enemies,
		summary.surviving_students,summary.total_students],23,HORIZONTAL_ALIGNMENT_CENTER,640)
	if session.native_score.get("supported",false):
		write_text(Vector2(192,416),"學級經驗　%d → %d" % [session.departure.initial_total,
			session.native_score.total_after],22,HORIZONTAL_ALIGNMENT_CENTER,640)
	if session.can_descend():
		draw_rect(DESCEND,Color(0.22,0.26,0.32))
		write_text(DESCEND.position+Vector2(0,30),"進入下一層",19,HORIZONTAL_ALIGNMENT_CENTER,DESCEND.size.x)
	draw_rect(CONTINUE,Color(0.22,0.26,0.32))
	write_text(CONTINUE.position+Vector2(0,28),"確認戰果",19,HORIZONTAL_ALIGNMENT_CENTER,CONTINUE.size.x)
