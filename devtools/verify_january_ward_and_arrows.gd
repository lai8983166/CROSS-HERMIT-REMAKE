extends SceneTree
## Three independent deployments from the same January school handoff.
const Sortie := preload("res://sim/school_sortie_session.gd")
const Roles := preload("res://sim/all_result_role_replay.gd")
const Field := preload("res://ui/player_first_battle_field.gd")
const Sound := preload("res://ui/sortie_sounds.gd")
const Anim := preload("res://sim/anim_timeline.gd")


func _initialize() -> void:
	call_deferred("run")


func has_program(field, program: int, age: int, feet: Vector2) -> bool:
	var pose := Anim.step_at(field.light.table.clips[str(program)], age)
	if pose.is_empty() or pose.step.layers.is_empty():return false
	for layer in pose.step.layers:
		var texture: Texture2D = field.light.textures.get(int(layer[0]))
		if texture == null:return false
		var at := Vector2(layer[1],layer[2])
		if layer[3]:at.x = -at.x - texture.get_width()
		if layer[4]:at.y = -at.y - texture.get_height()
		if not field.light.layers.any(func(draw):return draw[2] == texture and draw[3] == feet + at):return false
	return true


func exercise(handoff: Dictionary, skill: int) -> bool:
	var s := Sortie.new()
	if not s.open(handoff) or s.scene_id != 37:return false
	while s._ending_phase == "opening":s.advance_opening(true)
	var who: int = {11:5,20:4,55:30}[skill]
	var caster := s.find_unit(who)
	var enemy := s.find_unit(1248)
	if skill == 55:
		if not s.cast_field_spell(who,caster.cell,skill):
			printerr("ward command failed ", caster.cell," ",caster.get("input",{}).get("equipped_skills"))
			return false
	else:
		var approach := Vector2i(42,8) if skill == 11 else Vector2i(43,9)
		if not s.command_move(who,approach):return false
		while s.elapsed < 3000 and not s.cast_aimed_skill(who,1248,skill):s.tick()
		if not s.aimed_skills.has(who):printerr("aim command failed ", skill," ",caster.cell," ", enemy.cell);return false
	var cast: Dictionary = s.field_spell if skill == 55 else s.aimed_skills[who]
	var start: int = cast.start
	var release: int = cast.release
	var field := Field.new()
	var sound := Sound.new()
	field.session = s
	root.add_child(field)
	root.add_child(sound)
	var data := OS.get_environment("CROSS_HERMIT_DATA")
	var ok := field.light.configure(data)
	field.visible_cells.resize(s.field_width * s.field_height)
	field.visible_cells.fill(1)
	var cues: Array = []
	sound.sound_started.connect(func(slot:int):cues.append([s.elapsed,slot]))
	sound.mount(field,data)
	s.tick()
	var feet: Vector2 = (field.origin+s.position(caster)).floor()
	field.light.refresh(field,[caster,enemy])
	var cast_program: int = {11:2047,20:2044,55:2048}[skill]
	ok = ok and has_program(field,cast_program,s.elapsed-start,feet) and cues.has([start+2,33])
	while s.elapsed < release:s.tick()
	if skill == 20:
		var opening := cues.count([release,20])
		ok = ok and opening == 1
		print("MAP37 poison arrow opening WAV 20 at ",release," requests ",opening)
	field.light.refresh(field,[caster,enemy])
	feet = (field.origin+s.position(caster)).floor()
	var release_program := 2096 if skill == 55 else 2042
	ok = ok and has_program(field,release_program,0,feet)
	var pose: Dictionary = s.catalog.skins[caster.skin_key].actions[str(skill)+"_attack"][field.pose_slot(caster,caster.facing)]
	print("MAP37 skill ",skill," caster ",who," cast/release ",start,"/",release," actor attack ",s.catalog.skins[caster.skin_key].source.local_file.get_file(),"/",pose.block,"/",pose.animation)
	if skill == 55:
		var recipients := s.units.filter(func(u):return u.has("magic_ward_started"))
		ok = ok and recipients.size() == 19 and caster.magic_ward_until == 10120
		var voices := cues.filter(func(q):return q == [release,55])
		ok = ok and caster in recipients and voices.size() == recipients.size()
		field.light.refresh(field,recipients)
		var ids := []
		for unit in recipients:
			ids.append(unit.instance_id)
			ok = ok and unit.magic_ward_started == release and field.light.active_ward(unit,release) == "magic_ward"
			ok = ok and field.light.active_ward(unit,unit.magic_ward_until).is_empty()
			ok = ok and has_program(field,1026,0,(field.origin+s.position(unit)).floor())
		while s.elapsed < release + 152:s.tick()
		field.light.refresh(field,[caster])
		ok = ok and has_program(field,1026,s.elapsed-release,(field.origin+s.position(caster)).floor())
		ok = ok and voices.size() == cues.filter(func(q):return q[1] == 55).size()
		print("MAP37 condition 51 recipients ",ids," expiry ",caster.get("magic_ward_until")," WAV 55 at release ",voices.size())
	elif handoff.get("arrow_impacts",false):
		var fire := release+(27 if skill == 11 else 34)
		var due := fire+(3 if skill == 11 else 0)
		var hp: int = enemy.limits.hp
		ok = ok and cast.get("arrow_start") == fire and field.light.layers.size() > 0
		while s.elapsed+3 < fire:s.tick()
		ok = ok and s.sync_effects.arrow_targets.is_empty() and enemy.limits.hp == hp
		s.tick()
		var arrows: Array = s.sync_effects.arrow_targets
		if arrows.size() == 1:
			var arrow: Dictionary = arrows[0]
			ok = ok and arrow.start == fire and arrow.due == due and arrow.id == 1248
			var effect := 3011 if skill == 11 else 3020
			var feet_at_target: Vector2 = (field.origin+s.position(enemy)).floor()+arrow.offset
			if s.elapsed < fire:
				field.light.refresh(field,[caster,enemy])
				ok = ok and not has_program(field,effect,0,feet_at_target)
				# Exercise the real renderer's intervening 60 Hz sample.
				s._accumulator = 0.5 / float(s.catalog.interaction.logic_hz)
			field.light.refresh(field,[caster,enemy])
			ok = ok and has_program(field,effect,0,feet_at_target)
			s._accumulator = 0.0
			if s.elapsed < due:
				ok = ok and not arrow.has("applied") and enemy.limits.hp == hp
				while s.elapsed < due:s.tick()
			ok = ok and arrow.get("applied",false) and enemy.limits.hp == hp-arrow.damage
			var hits := s.combat_feedback.filter(func(h):return h.target == 1248 and h.attack == skill)
			ok = ok and hits.size() == 1 and field.light.hit_program(hits[0]) == 0
			ok = ok and hits[0].frame == s.frame and hits[0].damage == arrow.damage
			if skill == 11:ok = ok and [due,28] in cues
			if skill == 20:ok = ok and s.poisoned_statues[1248].next == due+180
			print("MAP37 v102 skill ",skill," release/actor/HP ",release,"/",fire,"/",due," ",arrow,
				" HP ",hp," -> ",enemy.limits.hp," target WAV 28 ",[due,28] in cues)
		else:ok = false
	else:
		var hits := s.combat_feedback.filter(func(h):return h.target == 1248 and h.attack == skill)
		if hits.size() != 1:ok = false
		else:
			var hit: Dictionary = hits[0]
			var impact := 3011 if skill == 11 else 3020
			ok = ok and hit.reaction == 1 and hit.damage == (75 if skill == 11 else 38) and hit.get("offset") == Vector2(3,2)
			ok = ok and hit.get("direct_skill") == skill and hit.frame == s.frame and field.light.hit_program(hit) == impact
			var target_feet: Vector2 = (field.origin+s.position(enemy)).floor() + hit.offset
			ok = ok and has_program(field,impact,0,target_feet)
			s.tick()
			if skill == 11:ok = ok and [release+2,28] in cues
			print("MAP37 target EFCT ",impact," ",hit," cast WAV ",[start+2,33] in cues," target WAV 28 ",[release+2,28] in cues)
	if skill != 55:
		var replay := Sortie.new()
		var trace := s.battle_trace()
		var admitted: bool = replay.open(handoff) and preload("res://sim/school_battle_record.gd").run_trace(replay,trace).supported
		ok = ok and admitted and replay.battle_trace()==trace and replay.find_unit(1248).limits==enemy.limits
		ok = ok and replay.combat_feedback==s.combat_feedback and replay.sync_effects.arrow_targets==s.sync_effects.arrow_targets
		print("MAP37 arrow ",skill," re-executed ",trace.commands.size()," commands at ",trace.ticks," ticks")
		replay.close()
	sound.close()
	sound.free()
	field.free()
	s.close()
	return ok


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:quit(2);return
	var handoff: Dictionary = Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var ok := true
	for skill in [55,11,20]:
		var passed := exercise(handoff,skill)
		if not passed:printerr("MAP37 check failed for skill ", skill)
		ok = ok and passed
	# The archived handoff predates the campaign rule; exercise both contracts on the same roster.
	handoff.arrow_impacts = true
	for skill in [11,20]:
		var passed := exercise(handoff,skill)
		if not passed:printerr("MAP37 signal check failed for skill ",skill)
		ok = ok and passed
	quit(0 if ok else 1)
