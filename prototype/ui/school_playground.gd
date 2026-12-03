extends Control
## Player-facing school slice; all state changes belong to the verified controller.

const YearTrial := preload("res://ui/school_year_trial.gd")
var year_worker := Thread.new()
var year_loader: YearTrial
var year_dialog: AcceptDialog

const Playground := preload("res://sim/school_playground.gd")
const Groups := preload("res://sim/school_teacher_group_replay.gd")
const StoryReader := preload("res://ui/school_story_reader.gd")
const Arrival := preload("res://ui/school_week_arrival.gd")
const Workroom := preload("res://ui/school_workroom.gd")
const MapPreview := preload("res://ui/school_scene_map_preview.gd")
const FieldTrial := preload("res://ui/school_field_trial.gd")
const CombatTrial := preload("res://ui/school_combat_trial.gd")
const ART := "res://assets/school/"

var school_audio := preload("res://ui/chapter_audio.gd").new()
var audio_overlays: Array = []
var school_music := 11
var model := Playground.new()
var cinema := preload("res://ui/school_cinema.gd").new()
static var _startup_presented := false
var auto_load := true
signal title_requested
var player_resume := false
var autosave := true
var save_path := Playground.SAVE_PATH
var catalog: Dictionary = {}
var _textures: Dictionary = {}
var selected_id := -1
var selected_kind := ""
var detail_id := 3
var selected_class := 0
var page := "groups"
var _message := ""
var _save_message := "尚未保存"
var teacher_buttons: Array = []
var student_buttons: Array = []
var class_buttons: Array = []
var class_labels: Array = []
var waiting_buttons: Dictionary = {}
var course_buttons: Dictionary = {}
var tab_buttons: Dictionary = {}
var wait_target: Button
var cancel_button: Button
var next_button: Button
var save_button: Button
var load_button: Button
var restart_button: Button
var battle_button: Button
var restart_dialog: ConfirmationDialog
var result_cards: Dictionary = {}
var last_battle_handoff: Dictionary = {}
var postbattle_panel: Control
var mvp_label: Label
var _groups: VBoxContainer
var _courses: VBoxContainer
var _results: VBoxContainer
var _waiting: HBoxContainer
var _detail: VBoxContainer
var _status: Label
var _class_caption: Label
var _guidance: Label
var _stage_labels: Array = []
var footer: Label
var panel: MarginContainer
var story_reader: StoryReader
var arrival: Arrival
var calendar: Label
var workroom: Workroom
var workroom_button: Button
var school_subtitle: Label
var _adventure: VBoxContainer
var adventure_projection: Dictionary = {}
var adventure_limits: Dictionary = {}
var adventure_member_buttons: Dictionary = {}
var adventure_start_button: Button
var adventure_status: Label
var adventure_round_label: Label
var map_preview: MapPreview
var adventure_map_button: Button
var adventure_trial_button: Button
var field_trial: FieldTrial
var combat_trial: CombatTrial
const NativeCampaign := preload("res://sim/school_native_campaign.gd")
var imported_campaign: NativeCampaign
var native_chapter_dialog: AcceptDialog
var native_reader: NativeCampaign.Chapter309Reader
var native_choices: Array[Button] = []
var native_return_dialog: ConfirmationDialog
var imported_sortie_open := false
const PlayerSortie := preload("res://ui/player_first_battle.gd")
var practice_trial := preload("res://ui/school_sortie_trial.gd").new()
var battle_error := AcceptDialog.new()
var sortie_trial: Control
var adventure_combat_button: Button


func _ready() -> void:
	Engine.time_scale = 1.0
	if not player_resume and get_tree().root.has_meta("school_playground_save_path"):
		save_path = get_tree().root.get_meta("school_playground_save_path")
	catalog = JSON.parse_string(FileAccess.get_file_as_string(ART+"catalog.json"))
	var theme := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","sans-serif"])
	theme.default_font = font
	theme.default_font_size = 16
	for state in ["normal","hover","pressed","disabled","focus"]:
		var color := "253d3d" if state == "normal" else "375953"
		if state == "disabled":
			color = "1d2c2d"
		var style := _style(color,6)
		style.content_margin_left = 8
		style.content_margin_right = 8
		theme.set_stylebox(state,"Button",style)
	theme.set_color("font_color","Button",Color("f0e7d0"))
	theme.set_color("font_disabled_color","Button",Color("738783"))
	theme.set_stylebox("panel","PanelContainer",_style("132b2b",12))
	self.theme = theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := TextureRect.new()
	background.texture = _texture("background.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var shade := ColorRect.new()
	shade.color = Color(0.035,0.085,0.075,0.86)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	panel = MarginContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		panel.add_theme_constant_override("margin_"+side,20)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	panel.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title_box)
	title_box.add_child(_label("纯洁之盾 · 学校",30,Color("ead6a3")))
	school_subtitle = _label("安排课程，让每一位学生有所成长。",15,Color("bacac0"))
	title_box.add_child(school_subtitle)
	calendar = _label("APRIL\n4月 · 第4周",20,Color("ead6a3"))
	calendar.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_child(calendar)
	var toolbar := HBoxContainer.new()
	column.add_child(toolbar)
	var narrative_bar := HBoxContainer.new()
	column.add_child(narrative_bar)
	for item in [["groups","编班"],["courses","授课安排"],["results","成长结果"]]:
		var key: String = item[0]
		var button := _button(item[1],func(): page = key; _message = ""; refresh())
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(115,38)
		toolbar.add_child(button)
		tab_buttons[key] = button
	var library := preload("res://ui/school_ybc_library.gd").new()
	library.name = "ChapterLibrary"
	add_child(library)
	add_child(cinema)
	if auto_load: _play_startup.call_deferred()
	var story_button := _button("剧情章节",func():library.popup_centered(Vector2i(760,420)))
	story_button.name = "open_chapter_library"
	var year_button := _button("学年试玩",func():_open_year(true))
	year_button.name="school_year_trial"
	narrative_bar.add_child(year_button)
	var native_file := FileDialog.new()
	native_file.title="读取原版学校档或重制续档"
	native_file.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	native_file.access=FileDialog.ACCESS_FILESYSTEM
	native_file.add_filter("*.sav, *.SAV, *.chschool","原版学校档与重制续档")
	native_file.add_button("重制续档目录",true,"resume")
	native_file.custom_action.connect(func(action):
		if action=="resume":
			var folder := ProjectSettings.globalize_path(NativeCampaign.SAVE_DIR)
			if DirAccess.make_dir_recursive_absolute(folder)==OK:native_file.current_dir=folder)
	native_chapter_dialog=AcceptDialog.new()
	native_chapter_dialog.title="Chapter309"
	native_chapter_dialog.dialog_hide_on_ok=false
	native_chapter_dialog.confirmed.connect(_advance_native_chapter)
	for index in range(2):
		var button := native_chapter_dialog.add_button("",false,str(index))
		native_choices.append(button)
	native_chapter_dialog.custom_action.connect(_select_native_chapter)
	add_child(native_chapter_dialog)
	native_return_dialog=ConfirmationDialog.new()
	native_return_dialog.title="返校记录"
	native_return_dialog.cancel_button_text="返回学校菜单"
	native_return_dialog.confirmed.connect(func():
		if imported_campaign!=null and not imported_campaign.departure().is_empty():_play_imported_sortie())
	add_child(native_return_dialog)
	add_child(native_file)
	native_file.file_selected.connect(_open_native_sortie)
	narrative_bar.add_child(_button("战斗教学",func():
		if practice_trial.open_tutorial():panel.hide()))
	narrative_bar.add_child(story_button)
	var cycle_dialog := preload("res://ui/school_cycle_dialog.gd").new()
	cycle_dialog.name = "CycleDialog"
	add_child(cycle_dialog)
	cycle_dialog.sortie_requested.connect(_open_native_sortie)
	var cycle_button := _button("周目继承",func():cycle_dialog.popup_centered(Vector2i(760,420)))
	cycle_button.name = "open_cycle"
	narrative_bar.add_child(cycle_button)
	var practice:=MenuButton.new()
	practice.text="对战练习"
	for map_id in [71,42,43]:practice.get_popup().add_item("MAP%d" % map_id,map_id)
	practice.get_popup().add_separator()
	var terrain_maps:=preload("res://sim/network_battle_session.gd").TERRAIN_MAPS
	for scenario in terrain_maps:
		practice.get_popup().add_item("MAP%d · 地形演练" % terrain_maps[scenario],scenario)
	practice.get_popup().id_pressed.connect(func(map_id):
		var names:={1000:_name(4),1001:_name(8)}
		for role in [3,4,6,8,9,10,11,12]:names[role]=_name(role)
		if practice_trial.open_network_practice(names,map_id):panel.hide())
	narrative_bar.add_child(practice)
	narrative_bar.add_child(_button("原档出击",func():native_file.popup_centered_ratio(0.75)))
	save_button = _button("保存",_manual_save)
	load_button = _button("读取",_load)
	restart_button = _button("重开",func(): restart_dialog.popup_centered(Vector2i(440,180)))
	for button in [save_button,load_button,restart_button]:
		button.custom_minimum_size = Vector2(64,38)
		toolbar.add_child(button)
	battle_button = _button("战斗预览",_open_battle)
	battle_button.custom_minimum_size = Vector2(96,38)
	toolbar.add_child(battle_button)
	workroom_button = _button("职务室",func(): page = "workroom"; _message = ""; refresh())
	workroom_button.custom_minimum_size = Vector2(74,38)
	toolbar.add_child(workroom_button)
	var mods_button := _button("模组",_open_mods)
	mods_button.tooltip_text = "查看模组目录、加载顺序和数据重载结果"
	narrative_bar.add_child(mods_button)
	if player_resume:
		narrative_bar.hide()
		for item in toolbar.get_children():
			if item not in tab_buttons.values() and item not in [save_button,load_button,workroom_button]:
				item.hide()
		toolbar.add_child(_button("標題",func(): title_requested.emit()))
	restart_dialog = ConfirmationDialog.new()
	restart_dialog.title = "重新开始本段试玩"
	restart_dialog.dialog_text = "将清空本段的编班、课程和成长结果，\n并替换当前保存的试玩进度。"
	restart_dialog.ok_button_text = "确认重开"
	restart_dialog.cancel_button_text = "保留当前进度"
	restart_dialog.confirmed.connect(_restart_confirmed)
	add_child(restart_dialog)
	_status = _label("",14,Color("becfc3"))
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toolbar.add_child(_status)
	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation",8)
	column.add_child(steps)
	for caption in ["01  编班 / 选课","02  授课成长","03  确认记录","04  本次MVP"]:
		var step := _label(caption,16)
		step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		steps.add_child(step)
		_stage_labels.append(step)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",14)
	column.add_child(body)
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var contents := VBoxContainer.new()
	left.add_child(contents)
	_build_groups(contents)
	_courses = VBoxContainer.new()
	_courses.add_theme_constant_override("separation",12)
	contents.add_child(_courses)
	_results = VBoxContainer.new()
	_results.add_theme_constant_override("separation",12)
	contents.add_child(_results)
	_adventure = VBoxContainer.new()
	_adventure.add_theme_constant_override("separation",12)
	contents.add_child(_adventure)
	var right := PanelContainer.new()
	right.custom_minimum_size.x = 300
	body.add_child(right)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation",8)
	right.add_child(_detail)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation",10)
	column.add_child(bottom)
	_guidance = _label("",16,Color("e2d3b2"))
	_guidance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guidance.custom_minimum_size.y = 48
	_guidance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_guidance)
	next_button = _button("",_next)
	next_button.custom_minimum_size = Vector2(210,48)
	bottom.add_child(next_button)
	footer = _label("第四周养成试玩 · 授课、成长、MVP与两段原版剧情。",13,Color("9ab1a4"))
	column.add_child(footer)
	story_reader = StoryReader.new()
	add_child(story_reader)
	story_reader.visible = false
	story_reader.command.connect(_story_command)
	story_reader.return_requested.connect(_close_story)
	story_reader.save_requested.connect(_manual_save)
	arrival = Arrival.new()
	add_child(arrival)
	arrival.visible = false
	arrival.review_requested.connect(func(): page = "results"; _message = ""; refresh())
	arrival.battle_requested.connect(_open_battle)
	arrival.save_requested.connect(_manual_save)
	arrival.restart_requested.connect(func(): restart_dialog.popup_centered(Vector2i(440,180)))
	arrival.continue_requested.connect(_open_fifth)
	workroom = Workroom.new()
	add_child(workroom)
	workroom.visible = false
	workroom.continue_requested.connect(_open_work_story)
	workroom.review_requested.connect(func(): page = "results"; _message = ""; refresh())
	workroom.save_requested.connect(_manual_save)
	workroom.battle_requested.connect(_open_battle)
	workroom.restart_requested.connect(func(): restart_dialog.popup_centered(Vector2i(440,180)))
	map_preview = MapPreview.new()
	add_child(map_preview)
	map_preview.closed.connect(func():
		if is_instance_valid(adventure_map_button): adventure_map_button.grab_focus())
	field_trial = FieldTrial.new()
	add_child(field_trial)
	field_trial.closed.connect(func():
		if is_instance_valid(adventure_trial_button): adventure_trial_button.grab_focus())
	combat_trial = CombatTrial.new()
	add_child(combat_trial)
	postbattle_panel=load("res://ui/school_postbattle_panel.gd").new();add_child(postbattle_panel)
	postbattle_panel.command.connect(func(value):_act(value);refresh())
	postbattle_panel.inherit_year_requested.connect(func():
		var data := preload("res://sim/school_cycle_export.gd").from_year(model.read_postbattle(),model._postbattle._task_grades)
		if cycle_dialog.cycle.load_school(data):
			cycle_dialog.active_path = ""
			cycle_dialog._refresh()
			cycle_dialog.popup_centered(Vector2i(760,420)))
	postbattle_panel.year_requested.connect(func():
		if save_path==YearTrial.SAVE_PATH:restart_dialog.popup_centered(Vector2i(440,180))
		else:_open_year(true))
	postbattle_panel.save_requested.connect(_manual_save)
	postbattle_panel.load_requested.connect(_load)
	add_child(practice_trial)
	add_child(battle_error)
	practice_trial.closed.connect(func(): panel.show();refresh())
	postbattle_panel.sortie_requested.connect(_open_sortie)
	combat_trial.result_handoff.connect(_accept_battle_handoff)
	combat_trial.closed.connect(func():
		page = "adventure"
		if model.read_postbattle().is_empty() and _message.is_empty(): _message="已返回学校准备。队伍与进度保持原样，可调整编班或再次试验。"
		panel.show()
		refresh()
		if model.read_postbattle().is_empty() and is_instance_valid(adventure_combat_button): adventure_combat_button.grab_focus())
	add_child(school_audio)
	audio_overlays = [library,cinema,cycle_dialog,story_reader,field_trial,combat_trial,practice_trial]
	for overlay in audio_overlays:
		overlay.visibility_changed.connect(_sync_school_audio)
	var started := {"supported":true} if player_resume and model.session != null else model.start()
	if not started["supported"]:
		_status.text = "试玩初始化失败"
		_guidance.text = "试玩素材缺失或已损坏，请恢复项目文件后重试。"
		next_button.disabled = true
		return
	if player_resume:
		_restore_view()
	elif auto_load:
		var loaded := model.load_week_state(save_path)
		if loaded["supported"]:
			_save_message = "已恢复备份" if loaded["status"] == "recovered_backup" else "已读取试玩存档"
			_restore_view()
		elif loaded["reason"] != "save_missing":
			_save_message = "存档读取失败，当前为新试玩"
	refresh()


func _sync_school_audio() -> void:
	if audio_overlays.any(func(overlay): return overlay.visible):
		school_audio.stop_all()
	elif school_music >= 0 and school_audio.requested_music != school_music:
		var issue := school_audio.request_music(school_music)
		if not issue.is_empty(): _status.text = issue


func _open_battle() -> void:
	var saved := model.save_week_state(save_path)
	if not saved["supported"]:
		_save_message = "保存失败"
		_message = "进度未能保存，暂时不能离开学校。"
		refresh()
		return
	get_tree().root.set_meta("school_playground_save_path",save_path)
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://main.tscn")


func _restore_view() -> void:
	selected_id = -1
	selected_kind = ""
	detail_id = 3
	for group in range(5):
		if _identity("teacher",group,-1) >= 0:
			selected_class = group
	page = "groups" if model.stage() in ["planning","fifth_planning"] else "results"
	if model.stage() == "story":
		page = "story"
	elif model.stage() == "arrival":
		page = "arrival"
	elif model.stage() == "fifth_story":
		page = "fifth_story"
	elif model.stage() == "fifth_completed":
		page = "arrival"
	elif model.stage() == "workroom_entry":
		page = "workroom_entry"
	elif model.stage() == "work_story":
		page = "work_story"
	elif model.stage() in ["workroom","work_completed"]:
		page = "workroom"


func _manual_save() -> void:
	var result := model.save_week_state(save_path)
	_save_message = "已保存试玩进度" if result["supported"] else "保存失败，当前进度尚未写入"
	_message = "安排、成长和剧情进度已保存。" if result["supported"] else "保存未成功。请保留当前窗口，稍后重试。"
	refresh()


func _load() -> void:
	var result := model.load_week_state(save_path)
	if result["supported"]:
		_restore_view()
		_save_message = "已恢复备份" if result["status"] == "recovered_backup" else "已读取试玩存档"
		_message = "当前存档无法读取，已恢复上一份备份。" if result["status"] == "recovered_backup" else "已恢复保存的安排与成长。"
	else:
		_message = "尚无试玩存档，请先保存。" if result["reason"] == "save_missing" else "存档读取失败，当前进度已保留。"
	refresh()


func _open_year(resume: bool) -> void:
	if year_worker.is_started():return
	year_dialog=AcceptDialog.new()
	year_dialog.title="学年试玩"
	year_dialog.dialog_text="正在重放学校指令以恢复学年进度……"
	year_dialog.exclusive=true
	year_loader=YearTrial.new()
	year_dialog.ok_button_text="取消"
	year_dialog.confirmed.connect(year_loader.cancel)
	year_dialog.canceled.connect(year_loader.cancel)
	add_child(year_dialog)
	year_dialog.popup_centered(Vector2i(400,140))
	var error := year_worker.start(year_loader.open.bind(resume))
	if error!=OK:
		year_dialog.queue_free()
		_message="无法启动学年读档。"
		refresh()


func _process(_delta: float) -> void:
	if not year_worker.is_started():return
	if year_worker.is_alive():
		var state := year_loader.progress()
		if state[1]>0 and not state[2]:
			year_dialog.dialog_text="正在重放学校指令 %d / %d" % [state[0],state[1]]
		return
	var result: Dictionary=year_worker.wait_to_finish()
	year_dialog.queue_free()
	if year_loader.progress()[2]:return
	if result.supported:
		model=result.model
		save_path=YearTrial.SAVE_PATH
		_restore_view()
		_message="已进入学年试玩。"
	else:
		_message="学年指令重放失败（%s）。" % result.reason
	refresh()


func _exit_tree() -> void:
	if year_worker.is_started():
		year_loader.cancel()
		year_worker.wait_to_finish()


func _restart_confirmed() -> void:
	if save_path==YearTrial.SAVE_PATH:
		_open_year(false)
		return
	var candidate := Playground.new()
	if not candidate.start()["supported"]:
		_message = "重新开始失败，当前进度已保留。"
		refresh()
		return
	if autosave and not candidate.save_file(save_path)["supported"]:
		_message = "无法替换存档，当前进度已保留。"
		refresh()
		return
	model = candidate
	_restore_view()
	selected_class = 0
	_save_message = "新试玩已保存" if autosave else "尚未保存"
	_message = "已重新开始，可尝试其他课程或安排。"
	refresh()


func _build_groups(parent: VBoxContainer) -> void:
	_groups = VBoxContainer.new()
	_groups.add_theme_constant_override("separation",8)
	parent.add_child(_groups)
	var heading := HBoxContainer.new()
	_groups.add_child(heading)
	heading.add_child(_label("班级安排",22,Color("ead6a3")))
	_class_caption = _label("",13,Color("bacdbf"))
	_class_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_class_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_class_caption.clip_text = true
	heading.add_child(_class_caption)
	for group in range(5):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",6)
		_groups.add_child(row)
		var select := _button("%d班" % (group+1),func(): selected_class = group; refresh())
		select.custom_minimum_size = Vector2(46,58)
		select.toggle_mode = true
		row.add_child(select)
		class_buttons.append(select)
		var teacher := _button("",func(): _cell("teacher",group,-1))
		teacher.custom_minimum_size = Vector2(105,58)
		row.add_child(teacher)
		teacher_buttons.append(teacher)
		var students := []
		for slot in range(4):
			var student := _button("",func(): _cell("student",group,slot))
			student.custom_minimum_size = Vector2(96,58)
			row.add_child(student)
			students.append(student)
		student_buttons.append(students)
		var status := _label("",13,Color("c9c9aa"))
		status.visible = false
		_groups.add_child(status)
		class_labels.append(status)
	var wait_heading := HBoxContainer.new()
	_groups.add_child(wait_heading)
	var title := _label("待命区",18,Color("ead6a3"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wait_heading.add_child(title)
	wait_target = _button("移到待命",func(): _move(-1,-1))
	wait_heading.add_child(wait_target)
	cancel_button = _button("取消选择",_cancel)
	wait_heading.add_child(cancel_button)
	_waiting = HBoxContainer.new()
	_waiting.custom_minimum_size.y = 58
	_groups.add_child(_waiting)


func _cell(kind: String, group: int, slot: int) -> void:
	if model.stage() not in ["planning","fifth_planning"]:
		var existing := _identity(kind,group,slot)
		if existing >= 0:
			detail_id = existing
		refresh()
		return
	if selected_id >= 0 and selected_kind == kind:
		_move(group,slot)
		return
	var identity := _identity(kind,group,slot)
	if identity >= 0:
		selected_id = identity
		selected_kind = kind
		detail_id = identity
		_message = ""
	else:
		_message = "先选择一位%s，再点击目标位置。" % ("教师" if kind == "teacher" else "学生")
	refresh()


func _identity(kind: String, group: int, slot: int) -> int:
	return Groups._word(model.planning_session().read_snapshot()["group_raw_bytes"],group*28+(0 if kind == "teacher" else 16+slot*2))


func _move(group: int, slot: int) -> void:
	if selected_id < 0 or model.stage() not in ["planning","fifth_planning"]:
		return
	if selected_kind == "student" and group >= 0 and _identity("teacher",group,-1) == -1:
		_message = "请先为这个班安排教师。"
		refresh()
		return
	var result := model.execute({"op":"plan_move" if model.stage() == "fifth_planning" else "move","kind":selected_kind,"member_id":selected_id,
		"target_group":group,"target_slot":slot})
	if result["supported"]:
		selected_class = group if group >= 0 else selected_class
		selected_id = -1
		selected_kind = ""
		_message = "班级安排已更新。"
		_save()
	else:
		_message = "请先为这个班安排教师。" if group >= 0 and _identity("teacher",group,-1) == -1 else "这个位置暂时无法安排该成员。"
	refresh()


func _cancel() -> void:
	selected_id = -1
	selected_kind = ""
	_message = ""
	refresh()


func _play_startup() -> void:
	if not _startup_presented and get_tree().current_scene == self:
		_startup_presented = true
		cinema.play_film("opening",$ChapterLibrary.audio.data_root)

func _act(command: Dictionary) -> bool:
	if model.stage() == "fifth_planning" and command["op"] in ["mode","course"]:
		command = command.duplicate(true)
		command["op"] = "plan_"+command["op"]
	var finishing_story: bool = model.stage() == "post_story"
	var result := model.execute(command)
	if not result["supported"]:
		_message = "本段操作次数已达保存上限，当前进度已保留。" if result.get("reason") == "save_command_limit" \
			else "当前安排还不能完成这一步，请检查教师、学生和课程。"
		return false
	_save()
	if finishing_story and model.stage() == "school_year_complete":
		cinema.play_film("ending",$ChapterLibrary.audio.data_root)
	return true


func _save() -> void:
	if not autosave:
		return
	var result := model.save_week_state(save_path)
	_save_message = "已自动保存" if result["supported"] else "保存失败：本次修改仅保留在内存"


func _choose(course: int) -> void:
	if model.stage() not in ["planning","fifth_planning"]:
		return
	if _act({"op":"mode","group":selected_class,"teaching":true}) and _act({"op":"course","group":selected_class,"course":course}):
		_message = "%d班已安排%s。" % [selected_class+1,catalog["courses"][str(course)]["name"]]
	refresh()


func _next() -> void:
	match model.stage():
		"planning":
			if _act({"op":"grow"}):
				page = "results"
				_message = "授课完成，可以查看学生的成长。"
		"grown":
			if _act({"op":"confirm"}):
				_message = "关系和职业进度已记录。"
		"confirmed":
			if _act({"op":"complete"}):
				_message = "本次MVP已记录。"
		"completed":
			if _act({"op":"story_start"}):
				page = "story"
		"story":
			page = "story"
		"story_completed":
			if _act({"op":"week"}):
				page = "arrival"
				_message = ""
		"arrival":
			page = "arrival"
			_message = ""
		"fifth_story","fifth_completed":
			_open_fifth()
		"workroom_entry":
			page = "workroom_entry"
			_message = ""
		"workroom","work_completed","work_story":
			page = "workroom"
			_message = ""
		"fifth_planning":
			page = "groups" if page in ["results","adventure"] else "adventure"
			selected_id = -1
			selected_kind = ""
			_message = ""
	refresh()


func _open_fifth() -> void:
	if model.stage() == "workroom_entry":
		if _act({"op":"workroom_open"}):
			page = "workroom"
		refresh()
		return
	if model.stage() == "arrival":
		if not _act({"op":"fifth_start"}):
			refresh()
			return
	if model.stage() == "fifth_completed":
		if _act({"op":"fifth_finish"}):
			page = "workroom_entry"
	elif model.stage() == "fifth_story":
		page = "fifth_story"
	_message = ""
	refresh()


func _open_work_story() -> void:
	if model.stage() == "fifth_planning":
		page = "groups"
	elif model.stage() == "workroom":
		if _act({"op":"work_start"}):
			page = "work_story"
	elif model.stage() == "work_story":
		page = "work_story"
	elif model.stage() == "work_completed":
		if _act({"op":"school_enter"}):
			_restore_view()
	_message = ""
	refresh()


func _story_command(op: String) -> void:
	if page == "work_story" and model.stage() == "work_story":
		if _act({"op":op}):
			if model.stage() == "work_completed":
				if _act({"op":"school_enter"}):
					_restore_view()
				else:
					page = "workroom"
			_message = ""
		refresh()
		return
	if page == "fifth_story" and model.stage() == "fifth_story":
		if _act({"op":op}):
			if model.stage() == "fifth_completed":
				page = "workroom_entry" if _act({"op":"fifth_finish"}) else "arrival"
			_message = ""
		refresh()
		return
	if page != "story" or model.stage() != "story":
		return
	if _act({"op":op}):
		page = "story" if model.stage() == "story" else "results"
		_message = "" if page == "story" else "本周剧情已结束，成长和MVP已保留。"
	refresh()


func _close_story() -> void:
	page = "workroom" if page == "work_story" else "arrival" if page == "fifth_story" else "results"
	_message = "阅读位置已保留，可继续阅读。"
	refresh()


func refresh() -> void:
	if model.session == null:
		return
	var post := model.read_postbattle()
	var flags: Dictionary = post.get("bundle",{}).get("flags",{}) if not post.is_empty() else model.school_music_flags()
	school_music = int(flags.get("0x7a55f6",11)) if int(flags.get("0x7e11a0",0)) == 0 else -1
	_sync_school_audio()
	if not post.is_empty():
		panel.hide();story_reader.hide();arrival.hide();workroom.hide()
		var names := {}
		for profile in post["bundle"]["school"]["member_profiles"]:
			var id: int=profile["member_id"]
			names[id]=_name(id)
		postbattle_panel.show_state(post,names,_save_message+" "+_message)
		return
	postbattle_panel.hide();panel.show()
	var stage := model.stage()
	var snapshot := model.planning_session().read_snapshot()
	var fifth_planning: bool = stage == "fifth_planning"
	school_subtitle.text = "调整本周的教师与学生，准备第五周必修冒险。" if fifth_planning else "安排课程，让每一位学生有所成长。"
	var week: Dictionary = model.state()["week"]
	calendar.text = "APRIL\n4月 · 第%d周" % (4 if week.is_empty() else week["after"]["week"])
	_status.text = _save_message
	workroom_button.visible = fifth_planning
	_groups.visible = page == "groups"
	_courses.visible = page == "courses"
	_results.visible = page == "results"
	_adventure.visible = fifth_planning and page == "adventure"
	for key in tab_buttons:
		tab_buttons[key].button_pressed = page == key
	var current := ["planning","grown","confirmed","completed"].find(stage)
	if current < 0:
		current = 3
	for index in range(4):
		_stage_labels[index].visible = not fifth_planning
		_stage_labels[index].add_theme_color_override("font_color",Color("ead6a3") if index <= current else Color("728b7d"))
	for group in range(5):
		class_buttons[group].button_pressed = selected_class == group
		var teacher := _identity("teacher",group,-1)
		_set_member(teacher_buttons[group],teacher,"教师")
		for slot in range(4):
			_set_member(student_buttons[group][slot],_identity("student",group,slot),"空位")
		var count: int = snapshot["group_raw_bytes"][group*28+14]
		var course := Groups._word(snapshot["group_raw_bytes"],group*28+10)
		var teaching: bool = snapshot["group_raw_bytes"][group*28+3] == 1
		var caption := "尚无教师 · 可安排教师后加入学生"
		if teacher >= 0:
			caption = "%d名学生 · 关系 %d" % [count,model.planning_session().view()["ratings"][group]["relationship_mean"]]
			caption += " · "+catalog["courses"].get(str(course),{"name":"未选课程"})["name"] if teaching else " · 等待安排授课"
			if fifth_planning:
				caption = "%d名学生 · 第五周必修冒险" % count
		class_labels[group].text = caption
		class_buttons[group].tooltip_text = caption
	_class_caption.text = "%d班 · %s" % [selected_class+1,class_labels[selected_class].text]
	wait_target.disabled = selected_id < 0 or stage not in ["planning","fifth_planning"]
	cancel_button.disabled = selected_id < 0
	_clear(_waiting)
	waiting_buttons.clear()
	for kind in ["teacher","student"]:
		for identity in snapshot["idle_teacher_ids" if kind == "teacher" else "idle_student_ids"]:
			var button := _button("",func(): selected_id = identity; selected_kind = kind; detail_id = identity; refresh())
			button.custom_minimum_size = Vector2(105,58)
			_waiting.add_child(button)
			_set_member(button,identity,"")
			waiting_buttons[identity] = button
	if waiting_buttons.is_empty():
		_waiting.add_child(_label("全部成员均已编班",15,Color("a0b5a8")))
	_refresh_courses()
	_refresh_detail()
	_refresh_results()
	if _adventure.visible:
		_refresh_adventure()
	next_button.text = {"planning":"开始授课","grown":"确认本周记录","confirmed":"评选本次MVP",
		"completed":"阅读本周剧情","story":"继续阅读剧情","story_completed":"进入第五周","arrival":"返回第五周",
		"fifth_story":"继续第五周剧情","fifth_completed":"前往职务室","workroom_entry":"返回职务室入口",
		"workroom":"返回职务室","work_story":"返回职务室","work_completed":"返回职务室",
		"fifth_planning":"必修冒险 · 出发准备"}[stage]
	var ready := false
	for rating in model.planning_session().view()["ratings"]:
		if rating["state"] == 4:
			ready = true
	next_button.disabled = stage == "planning" and not ready
	if fifth_planning and page in ["results","adventure"]:
		next_button.text = "返回第五周编班"
	_guidance.text = {"planning":"选择成员，再点目标位置。进入「授课安排」选择课程。",
		"grown":"学生成长已完成。确认记录后，可评选本次MVP。","confirmed":"本周记录已确认。下一步记录MVP。",
		"completed":"本次MVP已记录，接下来阅读本周剧情。","story":"可从保存的位置继续阅读本周剧情。",
		"story_completed":"本周剧情已结束，接下来进入第五周。","arrival":"这是第四周的成长回顾，可返回第五周继续剧情。",
		"fifth_story":"第五周阅读位置已保存，可以继续剧情。","fifth_completed":"第五周剧情已读完，接下来前往职务室。",
		"workroom_entry":"已到达职务室入口，可以听取巡逻班建议后进入学校。",
		"workroom":"职务室对白与阅读位置已保留。","work_story":"职务室对白可以继续阅读。",
		"work_completed":"巡逻班建议已听完，可以进入第五周学校。",
		"fifth_planning":"本周有必修冒险，完成前不能授课。可以先调整教师与学生。"}[stage]
	if _adventure.visible:
		_guidance.text = "当前队伍已准备好；战斗暂未开放，可返回编班调整。" if adventure_projection.get("ready",false) \
			else "请返回编班，为教师安排至少一名学生，再查看出发准备。"
	if selected_id >= 0:
		_guidance.text = "已选%s · 点击目标%s位置，或移到待命。Esc取消。" % [_name(selected_id),"教师" if selected_kind == "teacher" else "学生"]
	if not _message.is_empty():
		_guidance.text = _message
	story_reader.visible = (page == "story" and stage == "story") or (page == "fifth_story" and stage == "fifth_story") or (page == "work_story" and stage == "work_story")
	if story_reader.visible and page == "story":
		story_reader.show_page(model.read_story_page(),model.state()["story"]["cursor"],
			model.state()["story"]["total"],model.story_catalog(),_save_message)
	elif story_reader.visible and page == "fifth_story":
		story_reader.show_page(model.read_fifth_page(),model.state()["fifth_story"]["cursor"],
			model.state()["fifth_story"]["total"],model.fifth_catalog(),_save_message,{
				"command_prefix":"fifth","art_root":"res://assets/school_fifth_story/",
				"calendar":"4月 · 第5周","return_label":"返回第五周",
				"ending_text":"结束剧情，前往职务室  →",
				"skip_prompt":"将跳过第五周剩余剧情并前往职务室。\n授课成长和本次MVP会保留。"})
	elif story_reader.visible:
		story_reader.show_page(model.read_work_page(),model.state()["work_story"]["cursor"],
			model.state()["work_story"]["total"],model.work_catalog(),_save_message,{
				"command_prefix":"work","art_root":"res://assets/school_workroom/",
				"portrait_slots":[8,7,10],
				"center_portraits":true,
				"calendar":"4月 · 第5周","return_label":"返回职务室",
				"ending_text":"结束对白，进入学校  →",
				"skip_prompt":"将跳过剩余巡逻班对白并进入第五周学校。\n成长、关系、MVP与必修冒险安排都会保留。"})
	arrival.visible = page in ["arrival","workroom_entry"] and stage in ["arrival","fifth_story","fifth_completed","workroom_entry"]
	if arrival.visible:
		arrival.show_arrival(model.state(),catalog,_save_message)
	workroom.visible = page == "workroom" and stage in ["workroom","work_story","work_completed","fifth_planning"]
	if workroom.visible:
		workroom.show_workroom(model.state(),_save_message)
	footer.text = "第四周养成试玩 · 授课、成长、MVP与原版剧情，可续接第五周。"
	if not week.is_empty():
		footer.text = "4月第5周 · 编班与必修冒险出发准备已开放；战斗暂未开放。"


func _refresh_courses() -> void:
	_clear(_courses)
	course_buttons.clear()
	_courses.add_child(_label("%d班 · 授课安排" % (selected_class+1),22,Color("ead6a3")))
	var selector := HBoxContainer.new()
	_courses.add_child(selector)
	for group in range(5):
		var button := _button("%d班" % (group+1),func(): selected_class = group; _message = ""; refresh())
		button.toggle_mode = true
		button.button_pressed = group == selected_class
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		selector.add_child(button)
	var teacher := _identity("teacher",selected_class,-1)
	var caption := "这个班尚无教师。请返回编班安排教师。"
	if teacher >= 0:
		caption = "授课教师 · "+_name(teacher)+"\n选择一门课程，所有在班学生都会参加。"
	var info := _label(caption,17,Color("bdd1c4"))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_courses.add_child(info)
	var available := []
	var listed := model.planning_session().list_courses(selected_class)
	if listed["supported"]:
		for category in listed["courses"]:
			for row in category:
				available.append(row[1])
	var snapshot := model.planning_session().read_snapshot()
	var assigned := Groups._word(snapshot["group_raw_bytes"],selected_class*28+10)
	var teaching: bool = snapshot["group_raw_bytes"][selected_class*28+3] == 1
	for course in [10,11,12]:
		var data: Dictionary = catalog["courses"][str(course)]
		var button := _button(data["name"]+"    "+("✓ 已安排" if teaching and assigned == course else "选择此课")+"\n"+data["subtitle"],func(): _choose(course))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 72
		button.disabled = course not in available or model.stage() != "planning"
		button.toggle_mode = true
		button.button_pressed = teaching and assigned == course
		button.tooltip_text = data["description"]
		_courses.add_child(button)
		course_buttons[course] = button
	var note := _label("课程影响成长点和技能学习机会。\n实际属性提升可在授课后查看；待命学生不参加。",15,Color("9db6a6"))
	if model.stage() == "fifth_planning":
		info.text = "第五周有必修冒险，完成前无法切换到授课。\n当前课程可以查看，授课选择暂时锁定。"
		note.text = "请先返回编班，调整本周冒险队伍。\n点击「必修冒险 · 出发准备」查看参战名单。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_courses.add_child(note)


func _refresh_adventure() -> void:
	_clear(_adventure)
	adventure_member_buttons.clear()
	adventure_projection = model.adventure_preparation()
	adventure_limits = model.adventure_combat_limits()
	var heading := HBoxContainer.new()
	_adventure.add_child(heading)
	var caption := _label("第五周 · 必修冒险",24,Color("ead6a3"))
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(caption)
	adventure_map_button = _button("查看本关地图",_open_current_map)
	adventure_map_button.disabled = not MapPreview.supports(adventure_projection)
	heading.add_child(adventure_map_button)
	adventure_trial_button = _button("队伍操作试验",_open_field_trial)
	adventure_trial_button.disabled = not adventure_limits.get("supported",false) or not adventure_limits.get("ready",false)
	heading.add_child(adventure_trial_button)
	adventure_combat_button = _button("战斗操作试验",_open_combat_trial)
	adventure_combat_button.disabled = adventure_trial_button.disabled
	heading.add_child(adventure_combat_button)
	adventure_round_label = _label("任务5 · 第1场 · 场景5",16,Color("becfc3"))
	_adventure.add_child(adventure_round_label)
	var supported: bool = adventure_projection.get("supported",false)
	var ready: bool = adventure_projection.get("ready",false)
	var text := "队伍已准备好"
	if not supported:
		text = "出发准备资料暂时无法读取，请保留当前编班。"
	elif not ready:
		var incomplete: Array = adventure_projection["incomplete_classes"]
		text = "请安排至少一个有教师与学生的班级。" if incomplete.is_empty() \
			else "%d班尚无学生，请返回编班补齐队伍。" % (incomplete[0]+1)
	adventure_status = _label(text,18,Color("cadbbd") if ready else Color("e6c095"))
	adventure_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_adventure.add_child(adventure_status)
	if ready:
		var round: Dictionary = adventure_projection["prepared"]["rounds"][0]
		_adventure.add_child(_label("参战队伍 · %d位教师 / %d名学生" % [round["teacher_ids"].size(),round["student_ids"].size()],18,Color("ead6a3")))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation",12)
		grid.add_theme_constant_override("v_separation",12)
		_adventure.add_child(grid)
		for identity in round["teacher_ids"]+round["student_ids"]:
			var member := int(identity)
			var button := _button("",func(): detail_id = member; refresh())
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size = Vector2(278,90)
			grid.add_child(button)
			_set_member(button,member,"")
			button.add_theme_constant_override("icon_max_width",58)
			button.add_theme_font_size_override("font_size",17)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.toggle_mode = false
			button.tooltip_text = "查看"+_name(member)+"的当前能力"
			var group := -1
			for index in range(5):
				if _identity("teacher",index,-1) == member:
					group = index
				for slot in range(4):
					if _identity("student",index,slot) == member:
						group = index
			button.text += "\n%d班 · %s" % [group+1,"教师" if member >= 101 else "学生"]
			if member < 101:
				var limits := {}
				if adventure_limits.get("supported",false):
					for entry in adventure_limits["students"]:
						if entry["input"]["character_id"] == member:
							limits = entry["limits"]
				button.text += "\n战斗数值暂不可用" if limits.is_empty() \
					else "\nHP %d  ·  MP %d" % [limits["hp_max"],limits["mp_max"]]
			adventure_member_buttons[member] = button
	if supported:
		var names := PackedStringArray()
		for member in adventure_projection["idle_teacher_ids"]+adventure_projection["idle_student_ids"]:
			names.append(_name(member))
		var idle := _label("待命成员 · "+("无" if names.is_empty() else "、".join(names)),16,Color("a3bcaf"))
		idle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_adventure.add_child(idle)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_adventure.add_child(space)
	adventure_start_button = _button("开始战斗",_start_fifth_battle)
	adventure_start_button.disabled = not ready or adventure_combat_button.disabled
	adventure_start_button.custom_minimum_size.y = 46
	_adventure.add_child(adventure_start_button)


func _open_current_map() -> void:
	if page != "adventure" or model.stage() != "fifth_planning":
		return
	if not map_preview.open_preview(model.adventure_preparation()):
		_message = "本关地图暂时无法查看，请保留当前编班。"
		refresh()


func _open_field_trial() -> void:
	if page != "adventure" or model.stage() != "fifth_planning": return
	var names := {}
	for identity in [3,4,9,101]: names[identity] = _name(identity)
	if not field_trial.open_trial(model.adventure_preparation(),model.adventure_combat_limits(),names):
		_message = "队伍操作试验暂时无法开启，请保留当前编班。"
		refresh()


func _start_fifth_battle() -> void:
	if page != "adventure" or model.stage() != "fifth_planning" or is_instance_valid(sortie_trial):
		return
	var battle = preload("res://ui/player_fifth_battle.gd").new()
	add_child(battle)
	battle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not battle.open_preparation(model.adventure_preparation(),model.adventure_combat_limits(),$ChapterLibrary.audio.data_root):
		battle.queue_free()
		_message = "队伍或地图未能载入，请核对当前编班。"
		refresh()
		return
	last_battle_handoff.clear()
	battle.result_handoff.connect(func(receipt):
		_accept_battle_handoff(receipt)
		battle._leave())
	_attach_battle(battle)
	panel.hide()


func _open_combat_trial() -> void:
	if page != "adventure" or model.stage() != "fifth_planning": return
	var names := {}
	for identity in [3,4,9,101]: names[identity] = _name(identity)
	if not combat_trial.open_trial(model.adventure_preparation(),model.adventure_combat_limits(),names):
		_message = "战斗操作试验暂时无法开启，请保留当前编班。"
		refresh()
	else:
		last_battle_handoff.clear()
		# The trial is modal: hidden school controls cannot receive keyboard focus.
		panel.hide()


func _open_native_sortie(path: String) -> void:
	var next := NativeCampaign.new()
	var resume := path.get_extension().to_lower()==NativeCampaign.EXTENSION
	if (next.load_progress(path) if resume else next.load_origin(path)):
		imported_campaign=next
		if resume:_show_native_return()
		else:_play_imported_sortie()
		return
	_message="未能载入出击记录。请核对原版学校档、重制续档及任务日期。"
	refresh()


func _play_imported_sortie() -> void:
	var handoff := imported_campaign.departure()
	if not handoff.is_empty() and _mount_sortie(handoff,imported_campaign):
		imported_sortie_open=true
		panel.hide()
		return
	_message="当前队伍或任务尚未接入战场。"
	refresh()


func _show_native_chapter() -> void:
	var page_data: Dictionary=native_reader.pages[native_reader.cursor]
	var question := native_reader.question()
	native_chapter_dialog.dialog_text=page_data.speaker+String.chr(10)+String.chr(10)+page_data.text
	native_chapter_dialog.get_ok_button().visible=not question
	native_chapter_dialog.ok_button_text="返校" if native_reader.choice>=0 and native_reader.cursor==native_reader.pages.size()-1 else "下一页"
	for index in range(native_choices.size()):
		native_choices[index].visible=question
		native_choices[index].text=native_reader.route.choice_labels[index]
	if not native_chapter_dialog.visible:native_chapter_dialog.popup_centered(Vector2i(820,300))


func _select_native_chapter(action: StringName) -> void:
	if action not in [&"0",&"1"] or not native_reader.select(int(str(action))):return
	_show_native_chapter()


func _advance_native_chapter() -> void:
	if not native_reader.complete and not native_reader.advance():return
	if not native_reader.complete:
		_show_native_chapter()
	else:
		if not imported_campaign.finish(sortie_trial.session,NativeCampaign.SAVE_DIR,native_reader.choice):
			native_chapter_dialog.dialog_text="返校记录保存失败。请重试。"
			return
		native_chapter_dialog.hide()
		sortie_trial._leave()
		_show_native_return()


func _show_native_return() -> void:
	var state := imported_campaign.state
	var result: Dictionary=state.last_result
	var levels := []
	for row in result.changes:
		if row.before_level!=row.level:levels.append("%s %d→%d" % [_name(row.id),row.before_level,row.level])
	var lines := ["%d 月第 %d 周　累计经验 %d" % [(int(state.school.month)-1)%12+1,state.school.week,state.score],
		"冒险 %d　评价 %d　经验 +%d　MVP %s" % [result.scene,result.grade,result.experience,_name(result.mvp) if result.mvp>=0 else "无"]]
	var items := []
	for group in result.loot:
		for item in group:
			if item>0:items.append(str(item))
	lines.append("获得道具：" + ("、".join(items) if not items.is_empty() else "无"))
	for i in range(0,levels.size(),4):lines.append("　".join(levels.slice(i,i+4)))
	lines.append("续档已保存到「原档出击」中的「重制续档目录」。")
	native_return_dialog.dialog_text=String.chr(10).join(lines)
	native_return_dialog.ok_button_text="继续本周出击" if not imported_campaign.departure().is_empty() else "完成"
	native_return_dialog.popup_centered(Vector2i(660,320))


func _open_sortie() -> void:
	var post := model.read_postbattle()
	if post.get("phase")!="sortie_pending":return
	if _mount_sortie(Playground.Postbattle.SortieRecord.school_departure(post.planning.handoff)):
		postbattle_panel.hide()
	else:
		_message="战场加载或队伍校验失败，已保存的出击记录保持不变。"
		refresh()


func _mount_sortie(handoff: Dictionary, campaign: NativeCampaign = null) -> bool:
	var battle := PlayerSortie.for_handoff(handoff)
	if campaign != null:
		battle.result_slots=campaign.result_slots
		battle.loot_preview=campaign.loot_groups
	add_child(battle)
	battle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not battle.open(handoff,$ChapterLibrary.audio.data_root):
		battle.queue_free()
		return false
	battle.result_confirmed.connect(_finish_sortie)
	_attach_battle(battle)
	return true


func _attach_battle(battle: Control) -> void:
	sortie_trial = battle
	audio_overlays.append(battle)
	battle.visibility_changed.connect(_sync_school_audio)
	battle.closed.connect(func():
		audio_overlays.erase(battle)
		sortie_trial = null
		battle.queue_free()
		imported_sortie_open = false
		panel.show()
		refresh()
		_sync_school_audio())
	battle.title_requested.connect(battle._leave)
	_sync_school_audio()


func _finish_sortie(session: RefCounted) -> void:
	if imported_sortie_open:
		if imported_campaign != null and session.scene_id == 31:
			var route := imported_campaign.chapter309(session)
			if not route.is_empty():
				native_reader = NativeCampaign.Chapter309Reader.new(route)
				_show_native_chapter()
				return
			battle_error.dialog_text = "当前战果或队伍无法接续十二月剧情。"
		elif imported_campaign != null and imported_campaign.finish(session):
			sortie_trial._leave()
			_show_native_return()
			return
		else:
			battle_error.dialog_text = "本次返校记录未保存。可重试，或返回学校菜单。"
	elif _act({"op":"sortie_finish","trace":Playground.Postbattle.SortieRecord.school_trace(session)}):
		sortie_trial._leave()
		return
	else:
		battle_error.dialog_text = "战斗记录未能通过结算校验。当前出击存档已保留。"
	sortie_trial.stage = "results"
	battle_error.popup_centered(Vector2i(520,140))


func _accept_battle_handoff(receipt: Dictionary) -> void:
	last_battle_handoff=receipt.duplicate(true)
	if receipt.get("successor")!="adv_ch003_pending": return
	var accepted := model.execute({"op":"battle_finish","trace":receipt.get("battle_trace",{})})
	if not accepted["supported"]:
		_message="战斗记录未通过重放校验，当前学校与存档保持原样。"
		return
	_message="法娜已正式入队。可阅读战后剧情，或保存后稍后继续。"
	_save()


func _refresh_detail() -> void:
	_clear(_detail)
	var profile := {}
	for row in model.planning_session().read_snapshot()["member_profiles"]:
		if row["member_id"] == detail_id:
			profile = row
	if profile.is_empty():
		return
	_detail.add_child(_label("成员详情",18,Color("ead6a3")))
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",14)
	_detail.add_child(header)
	header.add_child(_portrait(detail_id,Vector2(78,78)))
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var name_label := _label(_name(detail_id),22,Color("f0e4c3"))
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_child(name_label)
	title.add_child(_label("教师" if detail_id >= 101 else "Lv.%d" % profile["level_50"],18))
	if detail_id >= 101:
		var note := _label("负责授课与班级安排。\n点击教师头像可调整班级。",16,Color("bacdbf"))
		if model.stage() == "fifth_planning":
			note.text = "负责本周冒险队伍。\n返回编班可调整教师与学生。"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(note)
		return
	_detail.add_child(HSeparator.new())
	for index in range(7):
		var row := HBoxContainer.new()
		_detail.add_child(row)
		var caption := _label(catalog["attribute_names"][index],15,Color("becfc3"))
		caption.custom_minimum_size.x = 42
		row.add_child(caption)
		var bar := ProgressBar.new()
		bar.min_value = 0
		bar.max_value = 135
		bar.value = profile["attributes"][index]
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size.y = 14
		bar.add_theme_stylebox_override("background",_style("0d2020",0))
		bar.add_theme_stylebox_override("fill",_style("779d86",0))
		row.add_child(bar)
		var value := _label(str(profile["attributes"][index]),16,Color("ead6a3"))
		value.custom_minimum_size.x = 32
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
	_detail.add_child(HSeparator.new())
	var info := _label("点击头像查看能力。\n同班成员共同授课，待命成员保留原有成长。",15,Color("9db6a6"))
	if model.stage() == "fifth_planning":
		info.text = "点击头像查看能力。\n同班成员为本周冒险做好准备；待命成员保留原有成长。"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(info)


func _refresh_results() -> void:
	_clear(_results)
	result_cards.clear()
	mvp_label = null
	_results.add_child(_label("第四周成长回顾" if model.stage() in ["workroom","work_story","work_completed","fifth_planning"] else "本周成长",22,Color("ead6a3")))
	var growth := model.session.read_settlement()
	if growth.is_empty():
		var hint := _label("安排课程并开始授课后，可以在这里查看成长与MVP。\n\n进入「授课安排」，选择一门课程后点击「开始授课」。",18,Color("bacdbf"))
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_results.add_child(hint)
		return
	var completed := model.session.read_result_handoff()
	if not completed.is_empty():
		var hero := PanelContainer.new()
		hero.add_theme_stylebox_override("panel",_style("3b4935",10))
		_results.add_child(hero)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",16)
		hero.add_child(row)
		row.add_child(_label("MVP",27,Color("f4d386")))
		row.add_child(_portrait(completed["recipient"],Vector2(64,64)))
		var text := VBoxContainer.new()
		row.add_child(text)
		mvp_label = _label(_name(completed["recipient"]),24,Color("f4dfad"))
		text.add_child(mvp_label)
		text.add_child(_label("本次成长累计 %d · MVP次数 %d→%d" % [completed["staged_total"],completed["old_count"],mini(completed["old_count"]+1,5)],14))
	var participants := []
	for packet in growth["packets"]:
		participants.append(packet["character_id"])
	var confirmation := model.session.read_confirmation()
	for index in range(3):
		var record: Dictionary = growth["records"][index]
		var old: Dictionary = growth["before_records"][index]
		var identity: int = record["character_id"]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",_style("213a34",8))
		_results.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",12)
		card.add_child(row)
		var portrait := _button("",func(): detail_id = identity; refresh())
		portrait.custom_minimum_size = Vector2(68,60)
		_set_member(portrait,identity,"")
		portrait.text = ""
		portrait.add_theme_constant_override("icon_max_width",56)
		row.add_child(portrait)
		result_cards[identity] = portrait
		var content := VBoxContainer.new()
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(content)
		var skill_count := 0
		for skill in range(84):
			if old["skill_statuses"][skill] != 2 and record["skill_statuses"][skill] == 2:
				skill_count += 1
		var caption := "%s · Lv.%d → %d" % [_name(identity),old["level_50"],record["level_50"]]
		if skill_count > 0:
			caption += " · 领悟%d项技能" % skill_count
		content.add_child(_label(caption,16,Color("e9d9ac")))
		var changes := PackedStringArray()
		for attribute in range(7):
			if old["attributes"][attribute] != record["attributes"][attribute]:
				changes.append("%s %d→%d" % [catalog["attribute_names"][attribute],old["attributes"][attribute],record["attributes"][attribute]])
		var summary := " · ".join(changes)
		if identity not in participants:
			summary = "本周待命 · 未参加授课"
		elif summary.is_empty():
			summary = "成长点已累计，属性尚未跨越下一阈值。"
		if not confirmation.is_empty() and identity in participants:
			summary += " · 本周记录已确认"
		var description := _label(summary,13,Color("bdd3bf"))
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(description)
	var note := _label("成长已结算；确认后记录关系、职业进度及本周活动。",15,Color("a9c6af"))
	if not confirmation.is_empty():
		note.text = "关系与职业进度已确认；本次结算不会重复发放。"
	if not completed.is_empty():
		note.text = "本次MVP已记录。继续阅读本周剧情，进度会自动保存。"
		if model.stage() == "story_completed":
			note.text = "本周剧情已结束。授课成长、关系、职业进度和MVP均已保留。"
		elif model.stage() in ["arrival","fifth_story","fifth_completed","workroom_entry","workroom","work_story","work_completed","fifth_planning"]:
			note.text = "第四周成长回顾 · 当前已到达第五周。\n成长和MVP不会再次发放；可返回第五周或进入战斗预览。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_results.add_child(note)


func _set_member(button: Button, identity: int, empty: String) -> void:
	button.text = _name(identity) if identity >= 0 else empty
	button.icon = _texture(catalog["characters"][str(identity)]["portrait"]) if catalog["characters"].has(str(identity)) else null
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width",38)
	button.add_theme_font_size_override("font_size",13)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.toggle_mode = true
	button.button_pressed = identity >= 0 and identity == selected_id
	button.tooltip_text = "点击选择"+_name(identity) if identity >= 0 else "点击放入已选择的成员"


func _name(identity: int) -> String:
	if catalog["characters"].has(str(identity)): return catalog["characters"][str(identity)]["name"]
	return {1:"凯洛特",2:"夏胧",5:"法娜",6:"艾尔雪",7:"罗沙丽亚",8:"奎丝忒",11:"希里邬司",13:"攸莉",14:"艾克索",15:"克莉丝",16:"格列佛",17:"柏尔德",18:"芙莉卡",19:"加德摩斯",20:"派洛斯",21:"昱荻",28:"哈兹班",32:"耶鲁法",107:"鲍贝斯",110:"帕佩修",115:"薛莉尔",116:"罗弗利",118:"芭特菈"}.get(identity,"成员 #%d" % identity)


func _texture(filename: String) -> Texture2D:
	if not _textures.has(filename):
		var image := Image.load_from_file(ART+filename)
		if image == null or image.is_empty():
			return null
		_textures[filename] = ImageTexture.create_from_image(image)
	return _textures[filename]


func _portrait(identity: int, dimensions: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = _texture(catalog["characters"][str(identity)]["portrait"])
	rect.custom_minimum_size = dimensions
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _label(caption: String, font_size := 16, color := Color("d8e1d6")) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	return label


static func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	return button


static func _style(background: String, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(background)
	style.border_color = Color("577267")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style


static func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


const Mods := preload("res://sim/mod_loader.gd")

func _open_mods() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "模组"
	dialog.ok_button_text = "返回学校"
	dialog.add_button("重新加载",true,"reload")
	dialog.add_button("打开目录",true,"folder")
	var update := func(message: String):
		var names := PackedStringArray()
		for package in Mods.manifest(): names.append(package.id)
		dialog.dialog_text = "%s\n加载顺序：%s\n%s" % [message," → ".join(names) if not names.is_empty() else "原版数据",ProjectSettings.globalize_path(Mods.ROOT)]
	dialog.custom_action.connect(func(action):
		if action == "folder":
			var folder := ProjectSettings.globalize_path(Mods.ROOT)
			if DirAccess.make_dir_recursive_absolute(folder) == OK: OS.shell_open(folder)
		else:
			update.call(_reload_mods()))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	update.call("目录中排序靠后的模组优先。")
	dialog.popup_centered()

func _reload_mods() -> String:
	var error := Mods.reload_packages()
	_save_message = "已载入 %d 个模组" % Mods.manifest().size() if error.is_empty() else error
	refresh()
	return _save_message

func _input(event: InputEvent) -> void:
	if postbattle_panel!=null and postbattle_panel.visible and event is InputEventKey and event.pressed and not event.echo:
		postbattle_panel.key(event);return
	if story_reader.visible and event is InputEventKey and event.pressed and not event.echo \
			and not story_reader.skip_dialog.visible:
		var prefix := "work" if page == "work_story" else "fifth" if page == "fifth_story" else "story"
		if event.keycode in [KEY_ENTER,KEY_SPACE,KEY_RIGHT]:
			_story_command(prefix+"_next")
		elif event.keycode == KEY_LEFT:
			_story_command(prefix+"_prev")
		elif event.keycode == KEY_ESCAPE:
			_close_story()
		else:
			return
		get_viewport().set_input_as_handled()
		return


func _unhandled_key_input(event: InputEvent) -> void:
	if postbattle_panel!=null and postbattle_panel.visible:return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel()
		get_viewport().set_input_as_handled()
