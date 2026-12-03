extends "res://ui/player_sortie_battle.gd"
## T0001 uses its own board script, camera cuts, title return.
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
	return super._load_mission(next)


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
