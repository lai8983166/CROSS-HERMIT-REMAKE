extends Node
## Play DxAnim opcode 2 on the same two original clocks advanced by each battle tick.
const Options := preload("res://sim/original_audio_options.gd")
static var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sortie_sounds.json"))
signal sound_started(slot: int)
var channels: Array[AudioStreamPlayer] = []
var streams: Dictionary = {}
var actor_starts: Dictionary = {}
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
	actor_starts.clear()
	effect_cursors.clear()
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


func _advance_track(bank: Dictionary, program: int, age: int, first_update := false) -> void:
	var track: Dictionary = bank.get(str(program), {})
	if track.is_empty() or age < -1:
		return
	_play_range(track, 0 if first_update and age == 2 else maxi(0, age), age + 1)


func _play_range(track: Dictionary, first: int, last: int) -> void:
	for tick in range(first, last + 1):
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
		if unit.has("sentry_action"):
			# The picture loops, but 50E requests the idle sound only on entry.
			var sentry_age: int=battle.elapsed-unit.sentry_started
			for event in field.sentry.track(unit).events:
				if event[0] in [sentry_age-1,sentry_age]:_play(event[1])
			continue
		var skin: Dictionary = field.skin_overrides.get(unit.skin_key, battle.catalog.skins[unit.skin_key])
		var action: String = unit.get("presentation_skill", "basic") + "_" + unit.visual
		if not skin.actions.has(action):
			action = unit.visual
		var pose: Dictionary = skin.actions[action][field.pose_slot(unit, unit.facing)]
		var filename: String = skin.source.local_file.get_file().to_upper()
		var bank: Dictionary = catalog.tracks.get(filename, {})
		var program := (int(pose.block) + 1) * 1000 + int(pose.animation)
		# The guard can start on either clock. Consume just the two completed
		# clocks so an even start does not play the strike before its signal.
		var exact: int=field.patrol_attack_start(unit)
		if exact>=0:
			var age: int=battle.elapsed-exact
			if bank.has(str(program)):_play_range(bank[str(program)],maxi(0,age-1),age)
			continue
		# Some release actions begin before the frame counter increments. Their
		# first observation is already at age two and still owns the opening cues.
		var start: int = unit.visual_started_frame
		_advance_track(bank, program, 2 * (battle.frame - start), actor_starts.get(unit.instance_id,-1) != start)
		actor_starts[unit.instance_id] = start
	var effects: Dictionary = catalog.tracks["EFCT.BIN"]
	for hit in battle.combat_feedback:
		var program: int = field.light.hit_program(hit)
		if program > 0:
			_advance_track(effects, program, 2 * (battle.frame - hit.frame))
	_advance_spells(battle, effects)


# Check both elapsed clocks, including the command clock for a cast accepted
# between battle updates. Keep a cursor per live effect, so delayed recipients
# and repeated refreshes cannot dispatch the same WAV twice.
var effect_cursors: Dictionary = {}


func _effect(bank: Dictionary, program: int, owner: String, start: int, now: int, active: Dictionary) -> void:
	if not bank.has(str(program)):
		return
	var key := "%s/%d/%d" % [owner, program, start]
	var age := now - start
	var previous: int = effect_cursors.get(key, -1)
	active[key] = age
	if age >= 0 and previous < age:
		_play_range(bank[str(program)], maxi(0, previous + 1), age)


func _advance_spells(battle, bank: Dictionary) -> void:
	var next := {}
	var casts: Array = [battle.field_spell, battle.healing_spell]
	casts.append_array(battle.other_field_casts.values())
	for caster in battle.aimed_skills:
		var aimed: Dictionary = battle.aimed_skills[caster].duplicate()
		aimed.caster = caster
		casts.append(aimed)
	var table: Dictionary = field.light.table
	for cast in casts:
		if not cast.has("start") or not table.skills.has(str(cast.skill)):
			continue
		var released: bool = battle.elapsed >= cast.release
		var program := int(table.skills[str(cast.skill)][int(released)])
		var start := int(cast.release if released else cast.start)
		_effect(bank, program, "caster%d" % cast.caster, start, battle.elapsed, next)
	for impact in battle.sync_effects.arrow_targets:
		_effect(bank, int(table.skills[str(impact.skill)][3]), "arrow%d/%d" % [impact.caster,impact.id],
			impact.start, battle.elapsed, next)
	for impact in battle.sync_effects.storm_targets:
		_effect(bank, 3073, "storm%d/%d" % [impact.caster, impact.id], impact.start, battle.elapsed, next)
	for effect in battle.sync_effects.instances:
		var program := int(table.skills[str(effect.skill)][2])
		if battle.elapsed < effect.start + int(table.clips[str(program)].duration):
			_effect(bank, program, "sync%d" % effect.caster, effect.start, battle.elapsed, next)
	for heal in battle.healing_visuals:
		var program := int(table.heals[str(heal.skill)])
		if battle.elapsed < heal.start + int(table.clips[str(program)].duration):
			_effect(bank, program, "heal%d" % heal.id, heal.start, battle.elapsed, next)
	for ward in battle.pending_wards:
		_effect(bank, ward.program, "ward%d" % ward.id, ward.start, battle.elapsed, next)
	for unit in battle.units:
		if unit.source_state != 1 or unit.limits.hp <= 0:continue
		var ward: String = field.light.active_ward(unit, battle.elapsed)
		if not ward.is_empty():
			_effect(bank, int(table.wards[ward]), "status%d" % unit.instance_id,
				int(unit[ward + "_started"]), battle.elapsed, next)
	effect_cursors = next
