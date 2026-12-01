extends AcceptDialog

const Player := preload("res://sim/school_ybc_player.gd")
const Save := preload("res://sim/school_ybc_save.gd")
var player := Player.new()
var initial := {}
var chapters := OptionButton.new()
var origin := Label.new()
var ending_button := Button.new()
var scene_title := Label.new()
var body := RichTextLabel.new()
var controls := VBoxContainer.new()
var save_picker := FileDialog.new()

func _ready() -> void:
	title = "剧情章节"
	ok_button_text = "返回学校"
	var column := VBoxContainer.new()
	add_child(column)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	for id in Player.source().get("chapters",{}):
		chapters.add_item("Chapter" + id)
		chapters.set_item_metadata(chapters.item_count-1,id)
	bar.add_child(chapters)
	_button(bar,"开始章节",_begin)
	_button(bar,"读取原版存档",func():save_picker.popup_centered_ratio(0.75)).name = "import_school_save"
	ending_button.text = "按存档重看结局"
	ending_button.name = "read_saved_ending"
	ending_button.disabled = true
	ending_button.pressed.connect(_ending)
	bar.add_child(ending_button)
	column.add_child(origin)
	column.add_child(scene_title)
	body.custom_minimum_size = Vector2(600,200)
	body.fit_content = false
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	column.add_child(controls)
	origin.text = "自由阅读 · 评级与个人消费从零开始"
	save_picker.access = FileDialog.ACCESS_FILESYSTEM
	save_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	save_picker.add_filter("*.sav, *.SAV","原版学校存档")
	save_picker.file_selected.connect(_import_save)
	add_child(save_picker)


func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label.replace(String.chr(92) + "n",String.chr(10))
	if parent == controls:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _import_save(path: String) -> void:
	var data := Save.decode(FileAccess.get_file_as_bytes(path))
	if data.is_empty():
		origin.text = "无法读取此学校存档"
		return
	initial = data
	ending_button.disabled = data.date not in [[15,4],[15,5]]
	origin.text = "%s · %d月第%d周" % [path.get_file(),(int(data.date[0])-1)%12+1,data.date[1]]
	_begin()


func _begin() -> void:
	if chapters.selected < 0:
		return
	player.start(chapters.get_selected_metadata(),initial)
	_refresh()


func _refresh() -> void:
	for child in controls.get_children():
		controls.remove_child(child)
		child.queue_free()
	scene_title.text = "Chapter%s" % player.chapter
	match player.status:
		"page":
			scene_title.text += "　" + player.speaker
			body.text = player.text.replace(String.chr(92) + "n",String.chr(10))
			var next := _button(controls,"继续",func():_advance(-1))
			next.grab_focus()
		"menu":
			body.text = "请选择"
			for i in player.options.size():
				_button(controls,player.options[i],_advance.bind(i))
			controls.get_child(0).grab_focus()
		"end":
			body.text = "章节结束"
		"error":
			body.text = player.error


func _advance(choice: int) -> void:
	player.advance(choice)
	_refresh()

func _ending() -> void:
	if initial.get("date",[]) not in [[15,4],[15,5]]:
		return
	for index in chapters.item_count:
		if chapters.get_item_metadata(index) == "097":
			chapters.select(index)
			_begin()
			return
