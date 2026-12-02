extends "res://ui/player_sortie_battle.gd"
## T0001 uses its own board script, camera cuts, title return and score screen.
const Dialogue := preload("res://ui/player_tactical_dialogue.gd")


static func for_handoff(handoff: Dictionary) -> Control:
	if handoff.get("prepared",{}).get("adventure_id",0) == 1:
		return new()
	return preload("res://ui/player_sortie_battle.gd").new()


func _create_objective_menu() -> MenuButton:
	return null


func _create_dialogue() -> Control:
	var page := Dialogue.new()
	page.data_root = data_root
	return page


func open(handoff: Dictionary, root: String) -> bool:
	return handoff.get("prepared",{}).get("adventure_id") == 1 and super.open(handoff,root)


func _load_mission(next: Combat) -> bool:
	var script_path := data_root.path_join("TACTICS/SCRIPT/BIG5/T0001.BIN")
	if FileAccess.get_sha256(script_path) != next.catalog.script_sha256: return false
	dialogue.program = FileAccess.get_file_as_bytes(script_path)
	dialogue.data_root = data_root
	results = _sheets("TACTICSRESULT/TACTICSRESULT.BIN",[0,1,2])
	return not results.is_empty()


func _start_mission_audio() -> void:
	audio.stop_all()
	var tracks: Array = audio.catalog.scenes.get(str(session.scene_id),[])
	if not tracks.is_empty(): audio.request_music(int(tracks.pick_random()))


func _initial_camera() -> Vector2:
	return Vector2(496,0)


func _show_notice() -> void:
	super()
	_set_camera(Vector2(496,15))


func _open_page() -> void:
	stage="opening"
	var offset: int=session._opening_pages[session._opening_index][0].offset
	if offset>=0x53a and offset<0x754:
		_set_camera(Vector2(496,400))
	elif offset>=0x754:_set_camera(Vector2(496,15))
	dialogue.present(session,session._opening_pages,0,1,session._opening_index)
	dialogue.show()
	queue_redraw()


func _event_page() -> void:
	var sub: int=session.one_mission.pending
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


func _present_ending() -> void:
	dialogue.present(session,ending_pages,0,session.ending_sub,ending_index)
	dialogue.show()


func _can_retreat() -> bool:
	return stage == "active"


func _retreated() -> void:
	stage = "closed"
	title_requested.emit()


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
