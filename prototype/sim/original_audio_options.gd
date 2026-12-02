extends RefCounted
## 0x4E2EC0 and 0x4E2EF0 map the ten original volume steps to hundredths of a dB.
const MUSIC := &"Original Music"
const SFX := &"Original Effects"
const VOICE := &"Original Voice"
const BUSES := [MUSIC, SFX, VOICE]
const MEDIA_DB := [-50.0, -30.0, -20.0, -15.0, -10.0, -8.0, -5.0, -4.0, -2.0, 0.0]
const EFFECT_DB := [-200.0, -10.0, -5.0, -2.5, 0.0, 2.0, 4.0, 6.0, 8.0, 20.0]
const SETTINGS := "user://original_audio.cfg"

static var levels := PackedInt32Array([5, 5, 5])
static var initialized := false


static func apply_saved(data_root := "") -> void:
	var defaults := PackedInt32Array([5, 5, 5])
	if not data_root.is_empty():
		var installed := data_root.get_base_dir().path_join("OPTION.BIN")
		if FileAccess.file_exists(installed):
			var data := FileAccess.get_file_as_bytes(installed)
			if data.size() == 40:
				for i in 3:
					var value := data.decode_s32(28 + i * 4)
					if value >= 0 and value <= 9:
						defaults[i] = value
	var config := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS):
		config.load(SETTINGS)
	for i in BUSES.size():
		if AudioServer.get_bus_index(BUSES[i]) == -1:
			var index := AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(index, BUSES[i])
		var saved: Variant = config.get_value("volume", BUSES[i], defaults[i])
		set_level(i, saved if saved is int and saved >= 0 and saved < 10 else defaults[i])
	initialized = true


static func route(player: AudioStreamPlayer, bus: StringName) -> void:
	if not initialized:
		apply_saved()
	player.bus = bus


static func set_level(channel: int, value: int) -> void:
	levels[channel] = value
	var index := AudioServer.get_bus_index(BUSES[channel])
	var db: float = EFFECT_DB[value] if channel == 1 else MEDIA_DB[value]
	AudioServer.set_bus_volume_db(index, db)


static func save() -> Error:
	var config := ConfigFile.new()
	for i in BUSES.size():
		config.set_value("volume", BUSES[i], levels[i])
	return config.save(SETTINGS)
