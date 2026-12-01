extends AcceptDialog

const Player := preload("res://sim/school_ybc_player.gd")
const Save := preload("res://sim/school_ybc_save.gd")
var player := Player.new()
var initial := {}
var audio := preload("res://ui/chapter_audio.gd").new()
var media_status := Label.new()
var opening := preload("res://ui/original_opening.gd").new()
var movie := VideoStreamPlayer.new()
var credits_screen := preload("res://ui/school_cinema.gd").new()
var screening := AcceptDialog.new()
var movie_picker := FileDialog.new()
var chapters := OptionButton.new()
var origin := Label.new()
var ending_button := Button.new()
var scene_title := Label.new()
var body := RichTextLabel.new()
var controls := VBoxContainer.new()
var save_picker := FileDialog.new()

func _ready() -> void:
	add_child(audio)
	add_child(credits_screen)
	credits_screen.visibility_changed.connect(func():
		if not credits_screen.visible: audio.music.stream_paused = false)
	visibility_changed.connect(func():
		if not visible:
			audio.stop_all()
			credits_screen.hide()
			screening.hide())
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
	var film_bar := HBoxContainer.new()
	column.add_child(film_bar)
	const Cinema := preload("res://ui/school_cinema.gd")
	for kind in Cinema.NAMES:
		var path := Cinema.source(kind,audio.data_root)
		if not path.is_empty():
			_button(film_bar,"播放" + Cinema.LABELS[kind],_show_movie.bind(path,kind=="demo")).name = "watch_" + kind
		elif FileAccess.file_exists(audio.data_root.path_join(Cinema.Original.FILMS[kind][0])):
			_button(film_bar,"播放"+Cinema.LABELS[kind],_play_original.bind(kind)).name = "watch_" + kind
	_button(film_bar,"播放原版片头首镜",_opening).name = "opening_preview"
	_button(film_bar,"打开过场影片…",func():movie_picker.popup_centered_ratio(0.7))
	column.add_child(origin)
	column.add_child(scene_title)
	column.add_child(media_status)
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
	movie_picker.access = FileDialog.ACCESS_FILESYSTEM
	movie_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	movie_picker.add_filter("*.ogv", "Ogg Theora 影片")
	movie_picker.file_selected.connect(_show_movie)
	add_child(movie_picker)
	screening.title = "过场影片"
	screening.ok_button_text = "返回章节"
	add_child(screening)
	screening.add_child(opening)
	screening.add_child(movie)
	movie.expand = true
	movie.finished.connect(func():
		if not movie.loop: screening.hide())
	opening.finished.connect(screening.hide)
	screening.visibility_changed.connect(func():
		if not screening.visible:
			opening.stop()
			movie.stop()
			movie.stream = null
			audio.music.stream_paused = false)


func _opening() -> void:
	audio.voice.stop()
	movie.hide()
	opening.show()
	if not opening.start(audio.data_root):
		media_status.text = "缺少片头素材或配乐"
		media_status.show()
		return
	audio.music.stream_paused = true
	screening.title = "原版片头 · 首镜"
	screening.popup_centered(Vector2i(720,560))


func _show_movie(path: String, repeat := false) -> void:
	audio.voice.stop()
	audio.music.stream_paused = true
	opening.hide()
	var clip := VideoStreamTheora.new()
	clip.file = path
	movie.stream = clip
	movie.loop = repeat
	movie.show()
	screening.title = path.get_file()
	screening.popup_centered(Vector2i(720,560))
	movie.play()
	if not movie.is_playing():
		screening.hide()
		media_status.text = "无法播放 " + path.get_file()
		media_status.show()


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
	audio.stop_all()
	player.start(chapters.get_selected_metadata(),initial)
	_refresh()


func _refresh() -> void:
	media_status.text = audio.apply_page(player.media_cues)
	media_status.visible = not media_status.text.is_empty()
	if player.status in ["end", "error"]: audio.stop_all()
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
	if player.status == "end" and player.chapter.begins_with("097") and player.chapter.length() == 4:
		_play_original("ending")

func _play_original(kind: String) -> void:
	audio.voice.stop()
	audio.music.stream_paused = true
	if not credits_screen.play_film(kind,audio.data_root):
		audio.music.stream_paused = false
		media_status.text = "无法播放，请检查原版 DATA 目录。"
		media_status.show()

func _ending() -> void:
	if initial.get("date",[]) not in [[15,4],[15,5]]:
		return
	for index in chapters.item_count:
		if chapters.get_item_metadata(index) == "097":
			chapters.select(index)
			_begin()
			return
