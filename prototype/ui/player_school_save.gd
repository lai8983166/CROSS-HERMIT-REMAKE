extends "res://ui/player_original_panel.gd"
signal canceled
signal stored(path: String)

const SaveList := preload("res://sim/player_save_list.gd")
const STORAGE := "user://saves"
const VISIBLE := 22
const NAME_HIT := Rect2(170,183,694,19)
const SAVE_HIT := Rect2(227,243,142,32)
const DELETE_HIT := Rect2(444,243,142,32)
const CANCEL_HIT := Rect2(661,243,142,32)
const ROW_HIT := Rect2(176,306,661,14*VISIBLE)
const YES_HIT := Rect2(405,390,103,30)
const NO_HIT := Rect2(517,390,103,30)
var cycle: RefCounted
var entries := []
var first := 0
var selected := -1
var filename := ""
var prompt := 0
var pending_path := ""
var pending_hash := ""
var failure := ""
var edit := LineEdit.new()


func _ready() -> void:
	super()
	read_sheets("SLPROG/SLPROG.BIN",[4,6,7,8])
	_refresh()
	filename = _new_name()
	edit.flat = true
	edit.max_length = 100
	edit.add_theme_font_override("font",font)
	edit.add_theme_font_size_override("font_size",11)
	edit.hide()
	add_child(edit)
	edit.text_submitted.connect(func(_value): _close_edit())
	edit.gui_input.connect(_edit_input)
	resized.connect(_fit_edit)


func _fit_edit() -> void:
	var factor := minf(size.x / CANVAS.size.x,size.y / CANVAS.size.y)
	edit.position = (size - CANVAS.size * factor) / 2 + NAME_HIT.position * factor
	edit.scale = Vector2.ONE * factor
	edit.size = NAME_HIT.size


func _close_edit() -> void:
	filename = edit.text.strip_edges()
	edit.hide()
	grab_focus()
	queue_redraw()


func _edit_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
		edit.accept_event()
		edit.hide()
		grab_focus()
		queue_redraw()


func _path() -> String:
	return ProjectSettings.globalize_path(STORAGE).path_join(filename + ".SAV").simplify_path()


func _local_slot(path: String) -> bool:
	var directory := ProjectSettings.globalize_path(STORAGE).simplify_path()
	if path.get_extension().to_lower() != "sav" or path.get_base_dir() != directory: return false
	var user_dir := DirAccess.open("user://")
	if user_dir == null or user_dir.is_link("saves"): return false
	var folder := DirAccess.open(directory)
	return folder == null or not folder.is_link(path.get_file())


func _refresh() -> void:
	entries = SaveList.entries().filter(func(row): return _local_slot(row.path))
	first = clampi(first,0,maxi(0,entries.size() - VISIBLE))
	selected = -1


func _new_name() -> String:
	var dt := Time.get_datetime_dict_from_system()
	var base := "ＣＨ儲存檔案XXXX%04d%02d%02d%02d%02d%02d" % [dt.year,dt.month,dt.day,dt.hour,dt.minute,dt.second]
	var candidate := base
	var suffix := 1
	while FileAccess.file_exists(STORAGE.path_join(candidate+".SAV")):
		candidate = base+"-%d" % suffix
		suffix += 1
	return candidate


func _draw() -> void:
	begin_drawing()
	sprite(4,0,0,1024,768)
	if not edit.visible: caption(178,196,filename,11,680)
	var hovered := _row_at(pointer)
	for row in mini(VISIBLE,entries.size() - first):
		var i := row + first
		var y := 306 + row * 14
		var stripe := Rect2(173,y,664,13)
		if i == hovered: draw_rect(stripe,Color8(32,160,0,128))
		if i == selected: draw_rect(stripe,Color8(192,160,0,160))
		caption(178,y+10,entries[i].name,11,441)
		caption(626,y+10,_date_column(entries[i].date),11,103)
		caption(734,y+10,_time_column(entries[i].time),11,104)
	if selected < 0: draw_rect(Rect2(444,243,141,31),Color8(1,1,1,160))
	if prompt: sprite(prompt,377,338,270,91)
	if not failure.is_empty(): caption(170,641,failure,13,690)
	draw_pointer()


func _date_column(value: String) -> String:
	return value.replace("年","年  ").replace("月","月  ")


func _time_column(value: String) -> String:
	var slash := value.find("/")
	if slash < 0: return value
	return value.substr(0,slash) + " " + value.substr(slash+1)


func _row_at(point: Vector2) -> int:
	if not ROW_HIT.has_point(point): return -1
	var index := first+floori((point.y - ROW_HIT.position.y)/14)
	return index if index < entries.size() else -1


func _select(row: int) -> void:
	selected = row
	filename = entries[row].name
	failure = ""
	queue_redraw()


func _request() -> void:
	if edit.visible: _close_edit()
	failure = ""
	if filename.is_empty() or not filename.is_valid_filename() or filename.ends_with("."):
		prompt = 6
		return
	var path := _path()
	if not _local_slot(path):
		failure = "無法寫入這個存檔位置。"
	elif FileAccess.file_exists(path):
		_ask(7,path)
	else:
		_write_slot(path,false)


func _ask(action: int,path: String) -> void:
	if not _local_slot(path): return
	pending_path = path
	pending_hash = FileAccess.get_sha256(path)
	if not pending_hash.is_empty(): prompt = action


func _write_slot(path: String,overwrite: bool) -> void:
	var ok := false
	if _local_slot(path) and DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK:
		if overwrite:
			var temp := path+".writing-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
			if cycle.save_school(temp):
				if FileAccess.get_sha256(path) == pending_hash and _local_slot(path):
					ok = DirAccess.rename_absolute(temp,path) == OK
				if not ok: DirAccess.remove_absolute(temp)
		else:
			ok = cycle.save_school(path)
	if not ok:
		failure = "儲存失敗，請重新選擇檔案。"
		return
	failure = ""
	_refresh()
	first = 0
	stored.emit(path)


func _answer(yes: bool) -> void:
	var action := prompt
	prompt = 0
	if yes and action in [7,8]:
		if not _local_slot(pending_path) or FileAccess.get_sha256(pending_path) != pending_hash:
			failure = "存檔已變更，請重新選擇檔案。"
			_refresh()
		elif action == 7:
			_write_slot(pending_path,true)
		elif DirAccess.remove_absolute(pending_path) == OK:
			_refresh()
			filename = _new_name()
		else: failure = "無法刪除存檔。"
	pending_path = ""
	pending_hash = ""


func _gui_input(event: InputEvent) -> void:
	_input_pointer(event)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				accept_event()
				if prompt: _answer(false)
				else: canceled.emit()
			KEY_ENTER,KEY_KP_ENTER:
				accept_event()
				if prompt: _answer(true)
				else: _request()
			KEY_UP,KEY_DOWN:
				if not prompt and not entries.is_empty():
					accept_event()
					_select(first if selected < 0 else clampi(selected + (-1 if event.keycode == KEY_UP else 1),0,entries.size()-1))
					first = clampi(first,selected - VISIBLE + 1,selected)
		queue_redraw()
		return
	if not event is InputEventMouseButton or not event.pressed or not CANVAS.has_point(pointer): return
	var p := pointer
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if not prompt:
			first = clampi(first+(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1),0,maxi(0,entries.size()-VISIBLE))
	elif event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if prompt:
			if prompt == 6:
				if Rect2(405,390,216,30).has_point(p): _answer(true)
			elif YES_HIT.has_point(p): _answer(true)
			elif NO_HIT.has_point(p): _answer(false)
		elif SAVE_HIT.has_point(p): _request()
		elif CANCEL_HIT.has_point(p): canceled.emit()
		elif DELETE_HIT.has_point(p) and selected >= 0: _ask(8,entries[selected].path)
		elif NAME_HIT.has_point(p):
			_fit_edit()
			edit.text = filename
			edit.show()
			edit.grab_focus()
			edit.select_all()
		elif _row_at(p) >= 0:
			if edit.visible: _close_edit()
			_select(_row_at(p))
		else:
			for i in 4:
				if Rect2(843,302+79*i,21,76).has_point(p):
					first = clampi(first+[-VISIBLE,-1,1,VISIBLE][i],0,maxi(0,entries.size()-VISIBLE))
					break
	queue_redraw()
