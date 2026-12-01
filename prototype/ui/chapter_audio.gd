extends Node

const VOICES := "res://data/chapter_voice_paths.json"
var music := AudioStreamPlayer.new()
var voice := AudioStreamPlayer.new()
var paths: Dictionary
var data_root: String


func _ready() -> void:
	data_root = OS.get_environment("CROSS_HERMIT_DATA")
	if data_root.is_empty():
		data_root = ProjectSettings.globalize_path("res://").path_join("../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	paths = JSON.parse_string(FileAccess.get_file_as_string(VOICES))
	add_child(music)
	add_child(voice)


func stop_all() -> void:
	for player: AudioStreamPlayer in [music, voice]:
		player.stop()
		player.stream = null


func apply_page(cues: Array) -> String:
	voice.stop()
	voice.stream = null
	var missing := PackedStringArray()
	for cue in cues:
		var relative := ""
		var target := music
		match int(cue[0]):
			63:
				relative = "SOUND/BGM/SE-001.MP3" if int(cue[1]) == 34 else "SOUND/BGM/M-%03d.MP3" % int(cue[1])
			64:
				music.stop()
				music.stream = null
				continue
			65:
				target = voice
				relative = "SOUND/VOICE/" + str(paths.get(str(int(cue[1])), ""))
		target.stop()
		target.stream = null
		var file := data_root.path_join(relative)
		if FileAccess.file_exists(file):
			var stream := AudioStreamMP3.load_from_file(file)
			if stream != null and stream.get_length() > 0:
				stream.loop = target == music
				target.stream = stream
				target.play()
				continue
		missing.append(relative)
	return "找不到或无法播放 " + ", ".join(missing) if not missing.is_empty() else ""
