extends Node
## Play DxAnim opcode 2 on the same two original clocks advanced by each battle tick.
const Options := preload("res://sim/original_audio_options.gd")
static var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sortie_sounds.json"))
signal sound_started(slot: int)
var channels: Array[AudioStreamPlayer] = []
var streams: Dictionary = {}
var field
var data_root := ""


func mount(canvas, path: String) -> void:
	close()
	field = canvas
	data_root = path
	field.session.battle_step_finished.connect(_advance)


func close() -> void:
	if field and field.session and field.session.battle_step_finished.is_connected(_advance):
		field.session.battle_step_finished.disconnect(_advance)
	field = null
	for player in channels:
		player.stop()
		player.stream = null
	streams.clear()


func _play(slot: int) -> void:
	if not streams.has(slot):
		streams[slot] = AudioStreamWAV.load_from_file(data_root.path_join(catalog.paths[slot]))
	if streams[slot] == null:
		return
	var channel: AudioStreamPlayer
	for player in channels:
		if not player.playing:
			channel = player
			break
	if channel == null:
		channel = AudioStreamPlayer.new()
		Options.route(channel, Options.SFX)
		add_child(channel)
		channels.append(channel)
	channel.stream = streams[slot]
	channel.play()
	sound_started.emit(slot)


func _advance_track(bank: Dictionary, program: int, age: int) -> void:
	var track: Dictionary = bank.get(str(program), {})
	if track.is_empty() or age < -1:
		return
	for tick in range(maxi(0, age), age + 2):
		var local_tick := tick
		if track.has("loop") and tick >= int(track.loop):
			local_tick = int(track.loop) + (tick - int(track.loop)) % int(track.period)
		for event in track.events:
			if int(event[0]) == local_tick:
				_play(int(event[1]))


func _advance() -> void:
	var battle = field.session
	for unit in battle.units:
		if unit.source_state != 1 or unit.limits.hp <= 0:
			continue
		var skin: Dictionary = field.skin_overrides.get(unit.skin_key, battle.catalog.skins[unit.skin_key])
		var action: String = unit.get("presentation_skill", "basic") + "_" + unit.visual
		if not skin.actions.has(action):
			action = unit.visual
		var pose: Dictionary = skin.actions[action][field.pose_slot(unit, unit.facing)]
		var filename: String = skin.source.local_file.get_file().to_upper()
		var bank: Dictionary = catalog.tracks.get(filename, {})
		var program := (int(pose.block) + 1) * 1000 + int(pose.animation)
		_advance_track(bank, program, 2 * (battle.frame - unit.visual_started_frame))
	var effects: Dictionary = catalog.tracks["EFCT.BIN"]
	for hit in battle.combat_feedback:
		var program: int = field.light.hit_program(hit)
		if program > 0:
			_advance_track(effects, program, 2 * (battle.frame - hit.frame))
