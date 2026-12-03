extends SceneTree
## Cast magic ward through the January field command and follow every recipient.
const Sortie := preload("res://sim/school_sortie_session.gd")
const Roles := preload("res://sim/all_result_role_replay.gd")
const Field := preload("res://ui/player_first_battle_field.gd")
const Sound := preload("res://ui/sortie_sounds.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:quit(2);return
	var h: Dictionary = Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	h.magic_ward_impacts = true
	var battle := Sortie.new()
	if not battle.open(h) or battle.scene_id != 37:quit(1);return
	while battle._ending_phase == "opening":battle.advance_opening(true)
	var caster := battle.find_unit(30)
	var field := Field.new()
	field.session = battle
	root.add_child(field)
	var sound := Sound.new()
	root.add_child(sound)
	var data_root := OS.get_environment("CROSS_HERMIT_DATA")
	if not field.light.configure(data_root):quit(1);return
	var cue_times := []
	sound.sound_started.connect(func(slot:int):
		if slot == 55:cue_times.append(battle.elapsed))
	sound.mount(field,data_root)
	if not battle.cast_field_spell(30,caster.cell,55):quit(1);return
	var release: int = battle.field_spell.release
	while battle.elapsed < release:battle.tick()
	var entries := battle.pending_wards.duplicate(true)
	var ok: bool = entries.size()==19 and caster.magic_ward_started==release
	var times := {}
	var latest := release
	for impact in entries:
		var unit := battle.find_unit(impact.id)
		var delay: int = impact.start - release
		if impact.id == 30:ok = ok and delay == 0
		else:ok = ok and delay >= 10 and delay <= 59 and not unit.has("magic_ward_started")
		ok = ok and impact.program==3066 and impact.offset.x >= -10 and impact.offset.x <= 9
		ok = ok and impact.offset.y >= -10 and impact.offset.y <= 9
		times[impact.start]=true
		latest=maxi(latest,impact.start)
	while battle.elapsed <= latest + 122:
		for impact in entries:
			var unit := battle.find_unit(impact.id)
			var started: bool = unit.get("magic_ward_started",-1) == impact.start
			ok = ok and started == (battle.elapsed >= impact.start)
			if started:ok = ok and unit.magic_ward_until == impact.start + impact.duration
		battle.tick()
	var expected := []
	for impact in entries:expected.append(ceili(impact.start/2.0)*2)
	expected.sort()
	ok = ok and times.size()>1 and expected==cue_times and battle.pending_wards.is_empty()
	print("MAP37 ward 55 release ",release," recipients ",entries.size()," cue ticks ",cue_times," last original clock ",latest)
	sound.close()
	sound.free()
	field.free()
	battle.close()
	quit(0 if ok else 1)
