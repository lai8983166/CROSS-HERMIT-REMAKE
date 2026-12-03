extends SceneTree
## Two real MAP37 commands from the same January departure, tested in separate sessions.
const Sortie := preload("res://sim/school_sortie_session.gd")
const Roles := preload("res://sim/all_result_role_replay.gd")
const Field := preload("res://ui/player_first_battle_field.gd")
const Sound := preload("res://ui/sortie_sounds.gd")


func _initialize() -> void:
	call_deferred("run")


func exercise(handoff: Dictionary, skill: int) -> bool:
	var s := Sortie.new()
	if not s.open(handoff) or s.scene_id != 37:return false
	while s._ending_phase == "opening":s.advance_opening(true)
	var caster := 28 if skill == 75 else 10
	var approach := Vector2i(36, 15) if skill == 75 else Vector2i(33, 18)
	var target := s.find_unit(1248)
	if not s.command_move(caster, approach):return false
	while s.elapsed < 1000 and not s.cast_aimed_skill(caster, 1248, skill):s.tick()
	if not s.aimed_skills.has(caster):return false
	var cast: Dictionary = s.aimed_skills[caster]
	var start: int = cast.start
	var release: int = cast.release
	var data := OS.get_environment("CROSS_HERMIT_DATA")
	var field := Field.new()
	var sound := Sound.new()
	field.session = s
	root.add_child(field)
	root.add_child(sound)
	var ok := field.light.configure(data)
	var cues: Array = []
	sound.sound_started.connect(func(slot: int):cues.append([s.elapsed, slot]))
	var program := 3103 if skill == 75 else 2008
	var matching_cue := [release, 43] if skill == 75 else [release + 2, 2]
	# The clip starts during the summoning pass, before frame is incremented.
	while s.elapsed < release - 2:s.tick()
	sound.mount(field, data)
	s.tick()
	var hits := s.combat_feedback.filter(func(event):return event.target == 1248 and event.attack == skill)
	if hits.size() == 1:
		var hit: Dictionary = hits[0]
		ok = ok and s.elapsed == release and hit.frame == s.frame and field.light.hit_program(hit) == program
		var feet: Vector2 = (field.origin + s.position(target)).floor()
		if skill == 75:
			ok = ok and hit.get("direct_skill") == 75 and hit.get("offset") == Vector2(1, 5) and hit.damage == 407
			feet += hit.offset
		else:
			ok = ok and hit.get("weapon_attack") == 101 and hit.get("variant") == 1 and hit.reaction == 3 and hit.damage == 182
		field.visible_cells.resize(s.field_width * s.field_height)
		field.visible_cells.fill(1)
		field.light.refresh(field, [s.find_unit(caster), target])
		var layer: Array = field.light.table.clips[str(program)].steps[0].layers[0]
		var texture: Texture2D = field.light.textures[int(layer[0])]
		ok = ok and field.light.layers.any(func(drawn):return drawn[2] == texture and drawn[3] == feet + Vector2(layer[1],layer[2]))
		s.tick()
		ok = ok and matching_cue in cues
		print("MAP37 skill ", skill, " caster ", caster, " target 1248 cast/release ", start, "/", release,
			" EFCT ", program, " ", hit, " sound clocks/slots ", cues)
	else:ok = false
	sound.close()
	sound.free()
	field.free()
	s.close()
	return ok


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:quit(2);return
	var handoff: Dictionary = Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var nova_ok := exercise(handoff, 75)
	var strike_ok := exercise(handoff, 2)
	if not nova_ok or not strike_ok:printerr("January target regression failed: ", [nova_ok, strike_ok])
	quit(0 if nova_ok and strike_ok else 1)
