extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var audio = view.audio
	var actor := view.session.find_unit(4)
	if not check(audio.session==view.session, "shared unit voice subscription"):return
	var expected := AudioStreamWAV.load_from_file(view.data_root.path_join("SOUND/PLW/UNITVOICE/TV004_0009.WAV"))
	var heard := false
	for seed_value in 64:
		audio.audio_seed = seed_value
		view.session.unit_voice_event.emit(actor,106)
		if audio.unit_channels.has(4):
			var channel: AudioStreamPlayer = audio.unit_channels[4]
			if channel.playing and channel.stream.data==expected.data:
				heard=true
				break
	check(heard,"original role 4 attack voice PCM")
	if DisplayServer.get_name()=="headless":return
	var bus := AudioServer.get_bus_index(&"Original Effects")
	var tap := AudioEffectCapture.new()
	tap.buffer_length=1
	var index := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus,tap,index)
	aim(3,57,true)
	var caster := view.session.find_unit(3)
	click(view.mini_point(caster.cell))
	click(view.field_point(caster.cell), MOUSE_BUTTON_RIGHT)
	await create_timer(0.12).timeout
	tap.clear_buffer()
	ticks(1)
	await create_timer(0.4).timeout
	var samples := tap.get_buffer(tap.get_frames_available())
	var peak := 0.0
	var active := 0
	for sample in samples:
		peak = maxf(peak,sample.abs().length())
		if sample.abs().length()>0.001:active+=1
	AudioServer.remove_bus_effect(bus,index)
	check(peak>0.01 and active>100,"non-silent original cast on effect bus")
	print("MAP",view.session.scene_id," mixed frames ",samples.size()," active ",active," peak ",peak)
