extends SceneTree
## Verify legal January school handoffs with the same jobs, adding passive 33 to 16 and 21.
const Sortie := preload("res://sim/school_sortie_session.gd")
const Roles := preload("res://sim/all_result_role_replay.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:quit(2);return
	var sessions:Array=[]
	for path in args:
		var session:=Sortie.new()
		var h:Dictionary=Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(path)))
		if not session.open(h):printerr("January school handoff rejected");quit(1);return
		while session._ending_phase=="opening":session.advance_opening(true)
		sessions.append(session)
	var before:Sortie=sessions[0]
	var after:Sortie=sessions[1]
	for member in [16,21]:
		var previous:=before.find_unit(member)
		var unit:=after.find_unit(member)
		var vital:int=unit.input.attributes[3]
		if 33 in previous.input.equipped_skills or not 33 in unit.input.equipped_skills:
			printerr("Missing original school equipment difference");quit(1);return
		if unit.combat.magic_body!=mini(255,previous.combat.magic_body+2+int(vital*5/100)) or unit.combat.magic_resist!=mini(99,previous.combat.magic_resist+10+int(vital*5/100)):
			printerr("Incorrect passive defense");quit(1);return
	var storm:=before.find_unit(3)
	var reach:=18+int(storm.input.attributes[2]*10/100)
	if before.cast_field_spell(3,storm.cell+Vector2i(reach+1,0),59) or not before.cast_field_spell(3,storm.cell+Vector2i(reach,0),59):
		printerr("Incorrect original field target range");quit(1);return
	var caster:=after.find_unit(7)
	var start_mp:int=caster.limits.mp
	if after.cast_field_spell(7,caster.cell+Vector2i(1,0),48) or not after.cast_field_spell(7,caster.cell,48):
		printerr("Spring targeting failed");quit(1);return
	if after.healing_spell.get("start",-1)!=after.elapsed or caster.limits.mp!=start_mp-300 or after.healing_spell.release!=60 or after.healing_spell.finish!=540:
		printerr("Spring cost or timing failed");quit(1);return
	while after.elapsed<60:after.tick()
	if after.sync_effects.instances.size()!=1 or after.sync_effects.instances[0].get("start")!=60:
		printerr("Missing Spring target animation signal");quit(1);return
	var impacts:Array=after.healing_impacts
	if impacts.is_empty():printerr("Missing allied healing");quit(1);return
	var intellect:int=caster.input.attributes[4]
	var minimum:=80+int(intellect*50/100)
	var maximum:=minimum+50+int(intellect*25/100)+4
	for hit in impacts:
		if hit.amount<minimum or hit.amount>maximum or after.find_unit(hit.id).side!=caster.side:
			printerr("Invalid source healing pulse");quit(1);return
	print("January passive defense, self targeting, MP ",start_mp,"→",start_mp-300,", and ",impacts.size()," allied healing impacts passed.")
	quit(0)
