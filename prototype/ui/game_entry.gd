extends Control

const Title := preload("res://ui/original_title.gd")
const LoadMenu := preload("res://ui/original_load_menu.gd")
const Extras := preload("res://ui/original_title_extras.gd")
const AudioSettings := preload("res://sim/original_audio_options.gd")
const Film := preload("res://ui/original_cinematic.gd")
const Cinema := preload("res://ui/school_cinema.gd")
const SaveList := preload("res://sim/player_save_list.gd")
const Cycle := preload("res://sim/school_cycle_session.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
const Story := preload("res://ui/player_story.gd")
const School := preload("res://ui/player_school.gd")
const PlayerBattle := preload("res://ui/player_sortie_battle.gd")
const FirstBattle := preload("res://ui/player_first_battle.gd")
const TITLE_WAIT := 3660.0 / 60.0

var data_root := ""
var screen := ""
var current: Control
var audio := preload("res://ui/chapter_audio.gd").new()
var click_sound := AudioStreamPlayer.new()
var idle_time := 0.0
var cycle := Cycle.new()
var campaign := Campaign.new()
var school_fields := {}
var school_raw := PackedByteArray()
var source_path := ""
var return_from_load := false
var notice := AcceptDialog.new()
var scene_fade:=preload("res://ui/player_scene_fade.gd").new()


func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(audio)
	data_root = audio.data_root
	AudioSettings.apply_saved(data_root)
	add_child(click_sound)
	click_sound.bus = AudioSettings.SFX
	notice.title = "Cross Hermit"
	notice.ok_button_text = "確定"
	add_child(notice)
	add_child(scene_fade)
	_play_opening()


func _mount(next: Control, destination: String) -> void:
	scene_fade.begin(screen,destination)
	if current:
		current.hide()
		remove_child(current)
		current.queue_free()
	current = next
	screen = destination
	add_child(current)
	current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _alert(message: String) -> void:
	notice.dialog_text = message
	notice.popup_centered(Vector2i(520,140))


func _play_opening() -> void:
	audio.stop_all()
	var movie := Cinema.source("opening",data_root)
	if not movie.is_empty():
		var video := VideoStreamPlayer.new()
		video.expand = true
		video.bus = AudioSettings.MUSIC
		var stream := VideoStreamTheora.new()
		stream.file = movie
		video.stream = stream
		_mount(video,"opening")
		video.finished.connect(_title)
		video.play()
		if video.is_playing(): return
	var film := Film.new()
	_mount(film,"opening")
	film.finished.connect(_title)
	if not film.start(data_root,"opening"):
		_title()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or (current is PlayerBattle and event is InputEventMouseMotion):
		# At fractional stretch the first letterbox pixel can localize to 1023.99994.
		var to_window := get_viewport().get_final_transform()
		var bounds := to_window * get_global_rect()
		var pixels := Rect2i(bounds.position.round(), bounds.end.round() - bounds.position.round())
		if not pixels.has_point(Vector2i((to_window * event.position).round())):
			if current is PlayerBattle:
				current.cancel_pointer_gesture()
				# Let Godot release its GUI mouse capture after cancelling the drag.
				if event is InputEventMouseButton and not event.pressed: return
			get_viewport().set_input_as_handled()
			return
	if screen != "opening": return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) or (
			event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_ESCAPE]):
		get_viewport().set_input_as_handled()
		_title()


func _title() -> void:
	audio.stop_all()
	cycle = Cycle.new()
	campaign = Campaign.new()
	school_fields = {}
	school_raw = PackedByteArray()
	source_path = ""
	var title := Title.new()
	title.data_root = data_root
	title.chosen.connect(_choose)
	title.idle_opening.connect(_play_opening)
	title.idle_restarted.connect(func(): idle_time = 0)
	idle_time = 0
	_mount(title,"title")


func _process(delta: float) -> void:
	if screen == "title" and current.allows_idle():
		idle_time += delta
		if idle_time >= TITLE_WAIT: current.leave_for_opening()


func _choose(action: String) -> void:
	match action:
		"load": _open_load(false)
		"new_game":
			var fresh := Cycle.new()
			fresh.native_page_waits = true
			if not fresh.new_game():
				_alert("無法建立新遊戲，請確認開局資料完整。")
				return
			cycle = fresh
			campaign = Campaign.new()
			source_path = ""
			_story(true)
		"exit": get_tree().quit()
		"option","multi":
			audio.stop_all()
			var extra := Extras.new()
			extra.data_root = data_root
			extra.action = action
			extra.canceled.connect(_title)
			_mount(extra,action)


func _open_load(from_school: bool) -> void:
	audio.stop_all()
	return_from_load = from_school
	var menu := LoadMenu.new()
	menu.data_root = data_root
	menu.set_entries(SaveList.entries())
	menu.canceled.connect(func():
		if return_from_load: _school()
		else: _title())
	menu.selected.connect(_load_slot)
	menu.sound_requested.connect(_menu_sound)
	_mount(menu,"load")


func _menu_sound(filename: String) -> void:
	var path := data_root.path_join("SOUND/PLW/COMMON/"+filename)
	if FileAccess.file_exists(path):
		var wav := FileAccess.get_file_as_bytes(path)
		# OFF.WAV ends on an odd PCM sample. Godot expects RIFF's alignment byte.
		if wav.size() % 2 == 1:
			wav.append(0)
			wav.encode_u32(4,wav.size()-8)
		click_sound.stream = AudioStreamWAV.load_from_buffer(wav)
		click_sound.play()


func _load_slot(path: String) -> void:
	if path in SaveList.LEGACY:
		var model := preload("res://sim/school_playground.gd").new()
		var result := model.load_week_state(path)
		if result.supported:
			var legacy := preload("res://school_playground.tscn").instantiate()
			legacy.auto_load = false
			legacy.player_resume = true
			legacy.save_path = path
			legacy.model = model
			legacy.title_requested.connect(_title)
			_mount(legacy,"legacy")
			return
	elif path.get_extension().to_lower() == Campaign.EXTENSION:
		var saved := Campaign.new()
		if saved.load_progress(path):
			var raw := SaveList.native_bytes(saved.origin_path)
			var fields := Cycle.Save.decode(raw)
			if not fields.is_empty():
				campaign = saved
				cycle = Cycle.new()
				source_path = path
				school_raw = raw
				school_fields = fields
				_sync_campaign_fields()
				_school()
				return
	else:
		var raw := SaveList.native_bytes(path)
		var fields := Cycle.Save.decode(raw)
		if not fields.is_empty():
			campaign = Campaign.new()
			campaign.load_origin(path)
			cycle = Cycle.new()
			cycle.load_school(raw)
			school_raw = raw
			school_fields = fields
			source_path = path
			_school()
			return
	_alert("讀取失敗。請確認存檔及其來源檔案完整。")


func _sync_campaign_fields() -> void:
	var state := campaign.state
	school_fields.date = [state.school.month,state.school.week]
	school_fields.students = state.school.student_ids.duplicate()
	if state.has("flags"): school_fields.flags = state.flags.duplicate()
	for group in state.classes:
		var members: Array = group.students.duplicate()
		while members.size() < 4: members.append(-1)
		school_fields.groups[group.group] = members
		school_fields.group_teachers[group.group] = group.teacher


func _story(with_card: bool) -> void:
	audio.stop_all()
	var view := Story.new()
	view.data_root = data_root
	view.card_asset = "TC0402" if cycle.phase == "second_week" else "TC0401"
	view.choice_selected.connect(_advance_story)
	view.proceed.connect(_advance_story)
	_mount(view,"story")
	if not with_card:
		view.show_page(cycle.player)
		audio.apply_page(cycle.player.media_cues)


func _advance_story(choice := -1) -> void:
	var previous := cycle.phase
	if not current.chapter_card:
		cycle.advance(choice)
	if cycle.player.status == "error":
		_alert(cycle.player.error)
		return
	match cycle.phase:
		"opening","entry","aftermath","second_week","return_entry":
			if previous == "aftermath" and cycle.phase == "second_week":
				_story(true)
			else:
				current.show_page(cycle.player)
				audio.apply_page(cycle.player.media_cues)
		"workroom":
			var office := preload("res://ui/player_workroom.gd").new()
			office.data_root = data_root
			office.background_id = cycle.player.state.adv_background
			office.week = cycle.raw.decode_s16(0x1a8)
			office.school_requested.connect(func():
				if cycle.enter_school(): _story(false))
			_mount(office,"workroom")
		"school":
			school_raw = cycle.raw
			school_fields = Cycle.Save.decode(school_raw)
			_school()


func _school() -> void:
	cycle.native_page_waits = true
	audio.stop_all()
	audio.request_music(int(school_fields.flags.get("0x7a55f6",11)))
	var view := School.new()
	view.fields = school_fields
	view.data_root = data_root
	var departure := campaign.departure()
	view.mission = school_raw.decode_s16(0x7aab16-Cycle.BASE) if campaign.rounds.is_empty() else int(departure.get("prepared",{}).get("adventure_id",0))
	view.score = school_raw.decode_s32(0x7a511c-Cycle.BASE) if campaign.state.is_empty() else int(campaign.state.score)
	for role in school_fields.students:
		var record: int = Cycle.Inherit.ROLES+role*0x4a0
		view.levels[role] = school_raw[record+0x50]
		view.jobs[role] = school_raw.decode_s16(record+6)
	for role in campaign.state.get("members",{}):
		view.levels[role] = campaign.state.members[role].level_50
		view.jobs[role] = campaign.state.members[role].job
	view.final_school = cycle.phase == "final_school"
	view.can_save = cycle.phase in ["school","final_school"]
	view.can_depart = not departure.is_empty()
	if not view.can_depart and cycle.phase == "school" and campaign.state.is_empty():
		view.can_depart = not Campaign.Return.from_save(school_raw).is_empty()
	view.return_to_title.connect(_title)
	view.load_requested.connect(func(): _open_load(true))
	view.save_requested.connect(_save_menu)
	view.depart_requested.connect(_depart)
	view.next_year_requested.connect(func():
		if cycle.confirm_year():
			source_path = ""
			campaign = Campaign.new()
			_story(true))
	_mount(view,"school")


func _save_menu() -> void:
	var menu := preload("res://ui/player_school_save.gd").new()
	menu.data_root = data_root
	menu.cycle = cycle
	menu.stored.connect(func(path: String): source_path = path)
	menu.canceled.connect(_school)
	_mount(menu,"save")


func _depart() -> void:
	if campaign.state.is_empty():
		if not campaign.load_origin_image(school_raw,source_path):
			_alert("無法讀取目前的出擊安排。")
			return
	var handoff := campaign.departure()
	if handoff.is_empty():
		_alert("無法讀取目前的出擊安排。")
		return
	var battle := FirstBattle.for_handoff(handoff)
	battle.loot_preview = campaign.loot_groups
	battle.result_slots = campaign.result_slots
	if battle is FirstBattle:
		battle.result_confirmed.connect(_first_result)
	else:
		if campaign.rounds.is_empty() and not _preserve_origin():
			battle.free()
			_alert("無法保存出擊記錄。")
			return
		battle.result_confirmed.connect(func(_session): _result(battle))
	battle.closed.connect(_school)
	battle.title_requested.connect(_title)
	audio.stop_all()
	_mount(battle,"sortie")
	if not battle.open(handoff,data_root):
		_school()
		_alert("無法開始目前的戰鬥。")


# Later campaign receipts must still resolve their source if a visible slot is overwritten.
func _preserve_origin() -> bool:
	var folder := ProjectSettings.globalize_path("user://campaign-origins")
	var expected: String = campaign.state.origin_sha
	var path := folder.path_join(expected+".SAV")
	if DirAccess.make_dir_recursive_absolute(folder) != OK: return false
	if not FileAccess.file_exists(path):
		var temp := path+".tmp-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
		var file := FileAccess.open(temp,FileAccess.WRITE)
		if not file: return false
		var ok := file.store_buffer(school_raw)
		file.close()
		if ok and FileAccess.get_sha256(temp)==expected:
			DirAccess.rename_absolute(temp,path)
		if FileAccess.file_exists(temp): DirAccess.remove_absolute(temp)
	if FileAccess.get_sha256(path)!=expected: return false
	campaign.origin_path = path
	return true


func _first_result(session: RefCounted) -> void:
	if screen != "sortie": return
	var next := campaign.settled_result(session)
	var returned := preload("res://sim/player_april_return.gd").materialize(school_raw,next,session.native_score)
	if returned.is_empty():
		current.stage = "results"
		_alert("無法完成初戰結算。")
		return
	var growth := preload("res://ui/player_growth.gd").new()
	growth.data_root = data_root
	for group in 5: growth.ratings.append(returned.decode_s16(0x7a529e-Cycle.BASE+112*group))
	growth.before = campaign.state
	growth.after = next
	growth.media.connect(audio.apply_page)
	growth.scheduled.connect(func():
		if cycle.begin_aftermath(returned):
			campaign = Campaign.new()
			source_path = ""
			_story(false))
	_mount(growth,"growth")


func _result(battle: Control) -> void:
	var route := campaign.chapter309(battle.session)
	if route.is_empty():
		_return_from_battle(battle,-1)
		return
	var reader := Campaign.Chapter309Reader.new(route)
	var dialog := AcceptDialog.new()
	dialog.title = "CHAPTER309"
	dialog.dialog_hide_on_ok = false
	dialog.exclusive = true
	battle.add_child(dialog)
	var choices := []
	for i in route.choice_labels.size():
		choices.append(dialog.add_button(route.choice_labels[i],false,str(i)))
	var refresh_page := func():
		var page: Dictionary = reader.pages[reader.cursor]
		dialog.dialog_text = page.speaker + String.chr(10) + String.chr(10) + page.text
		dialog.get_ok_button().visible = not reader.question()
		for button in choices: button.visible = reader.question()
	dialog.custom_action.connect(func(action):
		if reader.select(int(str(action))): refresh_page.call())
	dialog.confirmed.connect(func():
		reader.advance()
		if reader.complete:
			dialog.hide()
			_return_from_battle(battle,reader.choice)
		else: refresh_page.call())
	refresh_page.call()
	dialog.popup_centered(Vector2i(780,300))


func _return_from_battle(battle: Control, choice: int) -> void:
	if not campaign.finish(battle.session,Campaign.SAVE_DIR,choice):
		battle.stage = "results"
		_alert("無法保存這次戰果。")
		return
	_sync_campaign_fields()
	cycle = Cycle.new()
	source_path = campaign.save_path
	battle._leave()
