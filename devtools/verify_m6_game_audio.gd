extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var school := preload("res://school_playground.tscn").instantiate()
	school.auto_load = false
	school.autosave = false
	root.add_child(school)
	var main: Node = school.school_audio
	if not _music(main,"M-011.MP3"): return _fail("school music")
	school.find_child("open_chapter_library",true,false).pressed.emit()
	if main.music.playing: return _fail("school overlaps chapter")
	var library := school.get_node("ChapterLibrary")
	library.hide()
	if not _music(main,"M-011.MP3"): return _fail("school resume")
	main.apply_page([[63,5]])
	main._process(0.75)
	if not _music(main,"M-011.MP3") or not is_equal_approx(main.music.volume_db,-25): return _fail("45-tick fade")
	main._process(0.75)
	if not _music(main,"M-005.MP3") or main.music.volume_db != 0: return _fail("90-tick switch")
	main.apply_page([[64]])
	main._process(1.5)
	if main.music.stream != null: return _fail("90-tick stop")
	var trial: Node = school.practice_trial
	if not trial.open_network_practice({},71): return _fail("practice entry")
	var battle: Node = trial.audio
	var expected: String = str(battle.catalog.music[str(battle.requested_music)]).get_file()
	if float(battle.requested_music) not in battle.catalog.scenes["71"] or not _music(battle,expected) or main.music.playing: return _fail("battle ownership")
	var unit: Dictionary = trial.session.controlled_units()[0]
	var role := int(unit.character_id)
	var source: Dictionary = trial.session.source_actors.get(unit.instance_id,{})
	if source.is_empty(): source = trial.session.reserves.get(unit.instance_id,{})
	if source.is_empty():
		var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(trial.session.DATA))
		for actor in original.roster:
			if int(actor.character_id) == role:
				source = actor
				break
	if source.is_empty() or str(source.record_hex).hex_decode().decode_u16(2) != role:
		return _fail("voice record identity")
	if role == int(unit.job): return _fail("fixture should distinguish role and job")
	# Use the independently measured 125th update for the job-10 school member.
	if int(unit.job) != 10 or int(battle.catalog.entrance_ticks["10"]) != 125: return _fail("entrance fixture")
	trial._physics_process(124.0/60.0)
	if trial.entrance_voices.all(func(waiting):return waiting.unit.character_id != role): return _fail("early entrance end")
	if battle.unit_channels.has(role): battle.unit_channels[role].stop()
	trial.audio_seed = 10
	trial._physics_process(1.0/60.0)
	if trial.entrance_voices.any(func(waiting):return waiting.unit.character_id == role): return _fail("late entrance end")
	var entrance := AudioStreamWAV.load_from_file(battle.data_root.path_join("SOUND/PLW/UNITVOICE/TV%03d_0003.WAV" % role))
	if not battle.unit_channels.has(role) or battle.unit_channels[role].stream.data != entrance.data: return _fail("entrance WAV")
	var button: Button = trial.member_buttons[unit.character_id]
	var samples := {}
	for suffix in ["_0007.WAV","_0048.WAV"]:
		var original := AudioStreamWAV.load_from_file(battle.data_root.path_join("SOUND/PLW/UNITVOICE/TV%03d%s" % [role,suffix]))
		samples[suffix] = original.data
	var heard := {}
	for seed_value in 64:
		if battle.unit_channels.has(role): battle.unit_channels[role].stop()
		trial.audio_seed = seed_value
		button.pressed.emit()
		if not battle.unit_channels.has(role) or not battle.unit_channels[role].playing: continue
		var sample: PackedByteArray = battle.unit_channels[role].stream.data
		for suffix in samples:
			if sample == samples[suffix]: heard[suffix] = true
		if heard.size() == samples.size(): break
	if heard.size() != 2: return _fail("selection variants")
	var speech: AudioStreamPlayer = battle.unit_channels[role]
	speech.stop()
	for seed_value in 64:
		trial.audio_seed = seed_value
		trial.session.unit_voice_event.emit(unit,106)
		if battle.unit_channels.has(role) and battle.unit_channels[role].playing: break
	var attack := AudioStreamWAV.load_from_file(battle.data_root.path_join("SOUND/PLW/UNITVOICE/TV%03d_0009.WAV" % role))
	if not speech.playing or speech.stream.data != attack.data: return _fail("attack WAV")
	# Issue the command through the visible battle control and inspect original PCM.
	speech.stop()
	var standby_events := []
	trial.session.unit_voice_event.connect(func(actor,event):
		if event == 3: standby_events.append(actor.instance_id))
	trial.standby_button.pressed.emit()
	for i in 30: trial.session.tick()
	if not standby_events.is_empty(): return _fail("premature standby")
	trial.session.tick()
	var wait_wave := AudioStreamWAV.load_from_file(battle.data_root.path_join("SOUND/PLW/UNITVOICE/TV%03d_0005.WAV" % role))
	if not standby_events.has(unit.instance_id) or not speech.playing or speech.stream.data != wait_wave.data: return _fail("standby UI WAV")
	var count := standby_events.size()
	trial.session.tick()
	if standby_events.size() != count: return _fail("repeated standby")
	trial.standby_button.pressed.emit()
	var trace: Dictionary = trial.session.battle_trace()
	var record := preload("res://sim/school_battle_record.gd")
	if not record.valid_trace(trace) or trace.commands.back().slice(1) != [16,0]: return _fail("standby trace")
	var replay := preload("res://sim/network_battle_session.gd").new()
	if not replay.start([3,6],[4,8],71): return _fail("standby replay setup")
	var replay_wait := []
	replay.unit_voice_event.connect(func(actor,event):
		if event==3: replay_wait.append(actor.instance_id))
	if not record.run_trace(replay,trace).supported or replay_wait != standby_events or replay.battle_trace()!=trace:
		return _fail("standby replay")
	var malformed: Dictionary = trace.duplicate(true)
	malformed.commands.back()[2] = 4
	if record.valid_trace(malformed): return _fail("invalid standby packet")
	var moving: Dictionary = replay.controlled_units()[0]
	var moved := false
	for offset in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
		if replay.command_move(moving.instance_id,moving.cell+offset):
			moved = true
			break
	if not moved: return _fail("standby movement fixture")
	var path_before: Array = moving.path.duplicate()
	if not replay.set_party_standby(true) or moving.path != path_before or path_before.is_empty():
		return _fail("standby interrupted ordered movement")
	if not replay.set_party_standby(false) or moving.has("standby_idle_ticks"):
		return _fail("pending standby cancellation")
	replay.close()
	for row in [[4,"0008"],[101,"0003"],[108,"0032"],[109,"0032"],[114,"0035"]]:
		speech.stop()
		for seed_value in 64:
			trial.audio_seed = seed_value
			trial.session.unit_voice_event.emit(unit,row[0])
			if speech.playing: break
		var original := AudioStreamWAV.load_from_file(battle.data_root.path_join("SOUND/PLW/UNITVOICE/TV%03d_%s.WAV" % [role,row[1]]))
		if not speech.playing or speech.stream.data != original.data: return _fail("event %d" % row[0])
	var enemy: Dictionary = trial.session.units.back()
	var received := []
	trial.session.unit_voice_event.connect(func(_unit,event): received.append(event))
	for reaction in [2,3]:
		trial.session.january_strike_impacts.append([trial.session.elapsed,enemy.instance_id,unit.instance_id,1,reaction])
		preload("res://sim/school_january_strike.gd").advance(trial.session)
	if received != [108,109]: return _fail("original reaction packet events")
	trial.session._apply_damage(enemy,unit,int(unit.limits.hp))
	var fall := AudioStreamWAV.load_from_file(battle.data_root.path_join("SOUND/PLW/UNITVOICE/TV%03d_0037.WAV" % role))
	if not speech.playing or speech.stream.data != fall.data: return _fail("defeat WAV")
	trial._leave()
	if battle.music.stream != null or speech.stream != null or not _music(main,"M-011.MP3"): return _fail("return cleanup")
	school.free()
	print("PASS school, chapter ownership, 45/90 tick fade, practice BGM, nine unit WAV slots, original attack reaction packet, defeat, return")
	quit()


func _music(audio: Node, filename: String) -> bool:
	return audio.music.playing and audio.music.stream.data == FileAccess.get_file_as_bytes(audio.data_root.path_join("SOUND/BGM").path_join(filename))


func _fail(message: String) -> void:
	printerr("FAILED ",message)
	quit(1)
