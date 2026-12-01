extends AcceptDialog
## Full movies captured from the player's installation may live outside DATA.
const NAMES := {"opening":"OPENING.OGV","demo":"DEMO.OGV","ending":"ENDING.OGV"}
const LABELS := {"opening":"片头","demo":"演示片","ending":"片尾"}
var screen := VideoStreamPlayer.new()
const Original := preload("res://ui/original_cinematic.gd")
var original := Original.new()

static func source(kind: String, data_root: String) -> String:
	if not NAMES.has(kind): return ""
	for folder in [OS.get_environment("CROSS_HERMIT_MOVIES"),data_root.path_join("MOVIE")]:
		if str(folder).is_empty(): continue
		var path := str(folder).path_join(NAMES[kind])
		if FileAccess.file_exists(path): return path
	return ""

func _ready() -> void:
	name = "SchoolCinema"
	exclusive = true
	ok_button_text = "跳过"
	var frame := AspectRatioContainer.new()
	frame.ratio = 4.0/3.0
	add_child(frame)
	frame.add_child(screen)
	frame.add_child(original)
	original.finished.connect(hide)
	screen.expand = true
	screen.finished.connect(func():
		if not screen.loop: hide())
	visibility_changed.connect(func():
		if not visible:
			screen.stop()
			screen.stream = null
			original.stop())

func play_film(kind: String, data_root: String) -> bool:
	var path := source(kind,data_root)
	if path.is_empty():
		if not original.start(data_root,kind): return false
		screen.hide()
		original.show()
		title = LABELS[kind]
		popup_centered_ratio(0.9)
		return true
	original.hide()
	screen.show()
	screen.loop = kind == "demo"
	var clip := VideoStreamTheora.new()
	clip.file = path
	title = LABELS[kind]
	screen.stream = clip
	popup_centered_ratio(0.9)
	screen.play()
	if not screen.is_playing():
		hide()
		return false
	return true
