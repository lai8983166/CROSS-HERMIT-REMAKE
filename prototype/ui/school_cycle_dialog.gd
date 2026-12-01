extends AcceptDialog
signal sortie_requested(path: String)
const Cycle := preload("res://sim/school_cycle_session.gd")
var cycle := Cycle.new()
var choose := FileDialog.new()
var output := FileDialog.new()
var subtitle := Label.new()
var body := RichTextLabel.new()
var actions := HBoxContainer.new()
var audio := preload("res://ui/chapter_audio.gd").new()
var active_path := ""
var active_sha := ""

func _ready() -> void:
	add_child(audio)
	visibility_changed.connect(func():
		if not visible: audio.stop_all()
		elif not cycle.raw.is_empty(): _refresh())
	title = "周目继承"
	ok_button_text = "返回学校"
	var column := VBoxContainer.new()
	add_child(column)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	_button(bar,"读取学校存档",func():choose.popup_centered_ratio(0.75))
	bar.add_child(subtitle)
	body.custom_minimum_size = Vector2(650,200)
	column.add_child(body)
	column.add_child(actions)
	for picker in [choose,output]:
		picker.access = FileDialog.ACCESS_FILESYSTEM
		picker.add_filter("*.sav, *.SAV","原版学校存档")
		add_child(picker)
	choose.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	output.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	choose.file_selected.connect(load_path)
	output.file_selected.connect(_save_path)
	body.text = "读取三月第5周的学校存档，可在确认本周安排后进入下一学年。"


func load_path(path: String) -> void:
	if not cycle.load_school(FileAccess.get_file_as_bytes(path)):
		subtitle.text = "无法读取该日期的学校存档"
		return
	audio.stop_all()
	active_path = path
	active_sha = cycle.source_sha
	_refresh()


func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _refresh() -> void:
	for child in actions.get_children():
		actions.remove_child(child)
		child.queue_free()
	var month := cycle.raw.decode_s16(0x1a6)
	var week := cycle.raw.decode_s16(0x1a8)
	subtitle.text = "第%d周目　%d月第%d周" % [cycle.raw.decode_s16(0x1a4),(month-1)%12+1,week]
	if cycle.phase not in ["opening","entry"]:
		audio.voice.stop()
		audio.voice.stream = null
		var id := cycle.raw.decode_s16(0x7a55f6-Cycle.BASE)
		var flag := int(cycle.player.state.get("flags",{}).get("0x7e11a0",0)) if cycle.phase == "workroom" or cycle.phase == "school" else 0
		if flag == 0 and id != audio.requested_music:
			var issue := audio.request_music(id)
			if not issue.is_empty(): subtitle.text += "　" + issue
	match cycle.phase:
		"final_school":
			body.text = "本学年的学校安排已就绪。"
			_button(actions,"确认安排，开始下一周目",func():
				if cycle.confirm_year():
					active_path = ""
					_refresh()
				else:
					body.text = "无法提交当前班级安排")
		"opening","entry":
			var missing := audio.apply_page(cycle.player.media_cues)
			if not missing.is_empty(): subtitle.text += "　" + missing
			body.text = cycle.player.speaker + "\n\n" + cycle.player.text.replace(String.chr(92)+"n","\n")
			_button(actions,"下一页",func():cycle.advance();_refresh()).grab_focus()
		"workroom":
			body.text = "职务室"
			_button(actions,"前往学校",func():cycle.enter_school();_refresh())
		"school":
			var members := []
			for i in cycle.raw.decode_s16(0x178):
				var id := cycle.raw.decode_s16(0x128+2*i)
				var name_text: String = Cycle.Player.source().speakers.get(str(id),str(id))
				members.append("%s　Lv.%d" % [name_text,cycle.raw[Cycle.Inherit.ROLES+id*0x4a0+0x50]])
			body.text = "四月第1周　学校\n\n" + "\n".join(members)
			_button(actions,"另存学校档",func():
				output.current_file = "cycle-%02d-april-1.SAV" % cycle.raw.decode_s16(0x1a4)
				output.popup_centered_ratio(0.75))
			_button(actions,"出击",_depart)


func _save_path(path: String) -> void:
	if cycle.save_school(path):
		active_path = path
		active_sha = FileAccess.get_sha256(path)
		_refresh()
		subtitle.text += "　已保存 " + path.get_file()
	else:
		subtitle.text = "请选择未使用的文件名，并确认目录可写"


func _depart() -> void:
	# Campaign battle resumes need a durable, content-identified school origin.
	if active_path.is_empty():
		var directory := ProjectSettings.globalize_path("user://original-school")
		if DirAccess.make_dir_recursive_absolute(directory) != OK:
			subtitle.text = "无法保存出击起点"
			return
		var expected: String = Cycle.Save.decode(cycle.raw).get("source_sha256","")
		var path := directory.path_join("cycle-" + expected + ".SAV")
		if expected.is_empty() or (not FileAccess.file_exists(path) and not cycle.save_school(path)) or FileAccess.get_sha256(path) != expected:
			subtitle.text = "出击起点校验失败"
			return
		active_path = path
		active_sha = expected
	if FileAccess.get_sha256(active_path) != active_sha:
		subtitle.text = "出击起点与当前学校状态不符"
		return
	hide()
	sortie_requested.emit(active_path)
