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
	_play_opening()


func _mount(next: Control, destination: String) -> void:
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
	view.proceed.connect(_advance_story)
	_mount(view,"story")
	if not with_card:
		view.show_page(cycle.player)
		audio.apply_page(cycle.player.media_cues)


func _advance_story() -> void:
	if not current.chapter_card:
		cycle.advance()
	match cycle.phase:
		"opening","entry":
			current.show_page(cycle.player)
			audio.apply_page(cycle.player.media_cues)
		"workroom":
			var office := TextureButton.new()
			office.texture_normal = ImageTexture.create_from_image(Image.load_from_file("res://assets/school_workroom/background.png"))
			office.ignore_texture_size = true
			office.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			_mount(office,"workroom")
			var back := Button.new()
			back.text = "回學級畫面"
			back.position = Vector2(838,717)
			back.size = Vector2(168,45)
			office.add_child(back)
			back.pressed.connect(func():
				if cycle.enter_school(): _story(false))
		"school":
			school_raw = cycle.raw
			school_fields = Cycle.Save.decode(school_raw)
			_school()


func _school() -> void:
	audio.stop_all()
	audio.request_music(int(school_fields.flags.get("0x7a55f6",11)))
	var view := School.new()
	view.fields = school_fields
	view.data_root = data_root
	view.score = school_raw.decode_s32(0x7a511c-Cycle.BASE) if campaign.state.is_empty() else int(campaign.state.score)
	for role in school_fields.students:
		view.levels[role] = school_raw[Cycle.Inherit.ROLES+role*0x4a0+0x50]
	for role in campaign.state.get("members",{}):
		view.levels[role] = campaign.state.members[role].level_50
	view.final_school = cycle.phase == "final_school"
	view.can_save = cycle.phase in ["school","final_school"]
	view.can_depart = not campaign.departure().is_empty()
	if not view.can_depart and cycle.phase == "school" and campaign.state.is_empty():
		view.can_depart = not Campaign.Return.from_save(school_raw).is_empty()
	view.return_to_title.connect(_title)
	view.load_requested.connect(func(): _open_load(true))
	view.save_requested.connect(func():
		if _save_origin():
			view.message = "已儲存　" + source_path.get_file()
			view.queue_redraw())
	view.depart_requested.connect(_depart)
	view.next_year_requested.connect(func():
		if cycle.confirm_year():
			source_path = ""
			campaign = Campaign.new()
			_story(true))
	_mount(view,"school")


func _save_origin() -> bool:
	var directory := ProjectSettings.globalize_path("user://saves")
	var expected := str(Cycle.Save.decode(cycle.save_image()).get("source_sha256",""))
	var path := directory.path_join("學級-%s.SAV" % expected.left(16))
	if expected.is_empty() or DirAccess.make_dir_recursive_absolute(directory) != OK or (
			not FileAccess.file_exists(path) and not cycle.save_school(path)) or FileAccess.get_sha256(path) != expected:
		_alert("無法儲存學級進度。")
		return false
	source_path = path
	return true


func _depart() -> void:
	if campaign.state.is_empty():
		if source_path.is_empty() and not _save_origin(): return
		if not campaign.load_origin(source_path):
			_alert("無法讀取目前的出擊安排。")
			return
	var battle := preload("res://ui/school_sortie_trial.gd").new()
	var names := {}
	for member in campaign.departure().get("participants",[]):
		names[member.character_id] = Cycle.Player.source().speakers.get(str(member.character_id),str(member.character_id))
	_mount(battle,"sortie")
	battle.closed.connect(_school)
	battle.result_confirmed.connect(func(_trace): _result(battle))
	if not battle.open_trial(campaign.departure(),{},names):
		_school()
		_alert("無法開始目前的戰鬥。")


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
		_alert("無法保存這次戰果。")
		return
	_sync_campaign_fields()
	cycle = Cycle.new()
	source_path = campaign.save_path
	battle._leave()
