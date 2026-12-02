extends Node
const AudioOptions := preload("res://sim/original_audio_options.gd")

const VOICES := "res://data/chapter_voice_paths.json"
static var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/game_audio.json"))
static var voice_paths: Dictionary
var music := AudioStreamPlayer.new()
var voice := AudioStreamPlayer.new()
var unit_channels: Dictionary = {}
var paths: Dictionary
var data_root: String
var next_stream: AudioStreamMP3
var fade_time := 0.0
var fade_ticks := 0
var fade_start_db := 0.0
var requested_music := -1


func _ready() -> void:
	data_root = OS.get_environment("CROSS_HERMIT_DATA")
	if data_root.is_empty():
		data_root = ProjectSettings.globalize_path("res://").path_join("../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	if voice_paths.is_empty():
		voice_paths = JSON.parse_string(FileAccess.get_file_as_string(VOICES))
	paths = voice_paths
	AudioOptions.route(music, AudioOptions.MUSIC)
	AudioOptions.route(voice, AudioOptions.VOICE)
	add_child(music)
	add_child(voice)


func stop_all() -> void:
	next_stream = null
	fade_ticks = 0
	requested_music = -1
	for player: AudioStreamPlayer in [music, voice] + unit_channels.values():
		player.stop()
		player.stream = null


func _next_music() -> void:
	var stream := next_stream
	next_stream = null
	music.stop()
	music.stream = stream
	music.volume_db = 0.0
	if stream != null:
		music.play()
	fade_ticks = 0


func _begin_fade() -> void:
	if not music.playing:
		_next_music()
		return
	fade_start_db = music.volume_db
	fade_ticks = 90
	fade_time = 0.0


func _process(delta: float) -> void:
	if fade_ticks == 0: return
	fade_time += delta
	var elapsed := mini(fade_ticks, floori(fade_time * 60.0))
	music.volume_db = lerpf(fade_start_db, -50.0, float(elapsed) / fade_ticks)
	if elapsed == fade_ticks:
		_next_music()


func request_music(id: int) -> String:
	var stream: AudioStreamMP3
	if id != 0:
		var relative: String = catalog.music.get(str(id),"")
		if relative.is_empty() or not FileAccess.file_exists(data_root.path_join(relative)):
			return "找不到音乐 %d %s" % [id,relative]
		stream = AudioStreamMP3.load_from_file(data_root.path_join(relative))
		if stream == null or stream.get_length() <= 0: return "无法播放 " + relative
		stream.loop = true
	requested_music = id
	next_stream = stream
	if fade_ticks == 0: _begin_fade()
	return ""


func play_unit(character: int, slot: int) -> void:
	if character < 1 or character > 12 or slot < 0 or slot >= catalog.unit_suffixes.size(): return
	var path := data_root.path_join("SOUND/PLW/UNITVOICE/TV%03d%s" % [character,catalog.unit_suffixes[slot]])
	if not FileAccess.file_exists(path): return
	var stream := AudioStreamWAV.load_from_file(path)
	if stream != null:
		if not unit_channels.has(character):
			var channel := AudioStreamPlayer.new()
			AudioOptions.route(channel, AudioOptions.VOICE)
			add_child(channel)
			unit_channels[character] = channel
		var channel: AudioStreamPlayer = unit_channels[character]
		channel.stream = stream
		channel.play()


func apply_page(cues: Array) -> String:
	voice.stop()
	voice.stream = null
	var missing := PackedStringArray()
	for cue in cues:
		match int(cue[0]):
			63,64:
				var issue := request_music(int(cue[1]) if int(cue[0]) == 63 else 0)
				if not issue.is_empty(): missing.append(issue)
			65:
				var relative := "SOUND/VOICE/" + str(paths.get(str(int(cue[1])), ""))
				var file := data_root.path_join(relative)
				if FileAccess.file_exists(file):
					var stream := AudioStreamMP3.load_from_file(file)
					if stream != null and stream.get_length() > 0:
						voice.stream = stream
						voice.play()
						continue
				missing.append("找不到或无法播放 " + relative)
	return "，".join(missing)
