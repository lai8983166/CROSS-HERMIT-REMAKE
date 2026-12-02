extends "res://ui/player_sortie_battle.gd"
## April week five owns a distinct command trace and staged school settlement.
signal result_handoff(receipt: Dictionary)
const OpeningStage := preload("res://ui/school_opening_stage.gd")
const MapPreview := preload("res://ui/school_scene_map_preview.gd")
const STOP := Rect2(423,635,135,40)
const STANDBY := Rect2(580,635,181,40)

class FifthSession extends Combat:
	var scene_id: int:
		get: return catalog.scene_id
	var elapsed: int:
		get: return 108000 - remaining_ticks

	func open_preparation(projection: Dictionary, limits: Dictionary) -> bool:
		if not limits.has("result_context") or not open(projection,limits): return false
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapPreview.CATALOG))
		if map.get("scene_id") != scene_id or map.get("atlas") != MapPreview.ATLAS: return false
		catalog.atlas = map.atlas
		catalog.atlas_sha256 = map.atlas_file_sha256
		for student in limits.students:
			find_unit(student.input.character_id).input = student.input.duplicate(true)
		return true

	func move_from_canvas(id: int, cell: Vector2i) -> bool:
		return command_move(id,cell)

var opening: OpeningStage


func open_preparation(projection: Dictionary, limits: Dictionary, root: String) -> bool:
	var next := FifthSession.new()
	if not next.open_preparation(projection,limits): return false
	data_root = root
	if not _mount_field(next):
		next.close()
		return false
	return true


func _load_mission(_next: Combat) -> bool:
	var next := OpeningStage.new()
	if not next.load_presentation():
		next.free()
		return false
	if opening: opening.free()
	opening = next
	dialogue.add_child(opening)
	opening.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opening.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return true


func _open_page() -> void:
	stage = "opening"
	(dialogue as Label).text = ""
	opening.show_page(session._opening_index)
	dialogue.show()


func _advance_opening(confirmed: bool) -> void:
	if not session.advance_opening(confirmed): return
	if session._ending_phase == "opening":
		_open_page()
	else:
		opening.free()
		opening = null
		_show_notice()


func _process(delta: float) -> void:
	if stage == "opening" and opening.display_ready() and not session.opening_snapshot().awaiting_confirmation:
		_advance_opening(false)
		return
	super(delta)


func _click_commands(at: Vector2) -> void:
	if STOP.has_point(at):
		for id in selected_members: session.stop(id)
	elif STANDBY.has_point(at):
		session.set_party_standby(not session.party_standby)


func _draw_commands() -> void:
	draw_rect(Rect2(396,600,398,168),Color("252831"))
	for button: Rect2 in [STOP,STANDBY]:
		draw_rect(button,Color("444b58"))
	write_text(STOP.position+Vector2(0,26),"停止",18,HORIZONTAL_ALIGNMENT_CENTER,STOP.size.x)
	write_text(STANDBY.position+Vector2(0,26),"解除全隊待命" if session.party_standby else "全隊待命",18,HORIZONTAL_ALIGNMENT_CENTER,STANDBY.size.x)


func _show_summary() -> void:
	stage = "results"
	dialogue.hide()


func _confirm() -> void:
	if stage == "opening":
		if not opening.display_ready():
			opening.finish_display()
		elif session.opening_snapshot().awaiting_confirmation:
			_advance_opening(true)
		return
	if stage != "results":
		super()
		return
	var phase: String = session.ending_snapshot().settlement.get("phase","")
	if phase in ["round_result","total_result"]:
		session.confirm_result()
		queue_redraw()
		return
	var receipt := session.take_handoff()
	if receipt.is_empty(): return
	stage = "closed"
	result_handoff.emit(receipt)


func _draw_results() -> void:
	var ending := session.ending_snapshot()
	var summary: Dictionary = ending.summary
	var settlement: Dictionary = ending.settlement
	var phase: String = settlement.get("phase","")
	var title: String = {"round_result":"本輪戰果","total_result":"總戰果","adv_pending":"戰果已確認"}.get(phase,"離開戰場")
	draw_rect(CANVAS,Color("191d26"))
	write_text(Vector2(192,162),title,32,HORIZONTAL_ALIGNMENT_CENTER,640)
	var lines := PackedStringArray()
	lines.append("擊破 %d　　生存 %d / %d" % [summary.defeated_enemies,summary.surviving_students,summary.total_students])
	if phase in ["round_result","total_result","adv_pending"]:
		lines.append("評價 %d　　總戰果 +%d" % [summary.terminal_choice.tactical_result_selector,settlement.score.total_delta])
		for row in settlement.score.characters:
			var name_: String = UnitPanel.Words.source().speakers.get(str(row.character_id),str(row.character_id))
			lines.append("%s　成長點 +%d" % [name_,row.staged_total])
		var items := PackedStringArray()
		for group in settlement.loot_groups:
			for item in group:
				if item > 0: items.append(str(item))
		if not items.is_empty(): lines.append("獲得道具　"+", ".join(items))
		if phase != "round_result":
			for row in settlement.growth.display_request:
				var name_: String = UnitPanel.Words.source().speakers.get(str(row.character_id),str(row.character_id))
				lines.append("%s　Lv.%d → %d" % [name_,row.level_before,row.level_after])
			lines.append("本輪最佳　"+str(UnitPanel.Words.source().speakers.get(str(settlement.recipient),settlement.recipient)))
	elif not ending.settlement_error.is_empty():
		lines.append(str(ending.settlement_error))
	for i in lines.size(): write_text(Vector2(96,218+30*i),lines[i],18,HORIZONTAL_ALIGNMENT_CENTER,832)
	var caption: String = {"round_result":"確認本輪戰果","total_result":"確認總戰果","adv_pending":"繼續戰後劇情"}.get(phase,"返回學校")
	draw_rect(CONTINUE,Color("444b58"))
	write_text(CONTINUE.position+Vector2(0,28),caption,19,HORIZONTAL_ALIGNMENT_CENTER,CONTINUE.size.x)


func _leave() -> void:
	if opening:
		opening.free()
		opening = null
	super()
