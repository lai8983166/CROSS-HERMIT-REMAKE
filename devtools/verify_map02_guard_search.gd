extends SceneTree
## Fixed week-two save. The idle checkpoints come from the original, the approaching student is a local positive control.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")
const Record := preload("res://sim/school_battle_record.gd")
const SOURCE := "30cc44433024e5d511cfd0ff991e03079c029db0d21caa0223098f1b56e5e0c7"
var failures := 0

func check(ok: bool, reason: String) -> void:
	if not ok:
		printerr(reason)
		failures+=1

func snapshot(s: Sortie) -> Array:
	return s.units.map(func(u):return [u.instance_id,u.source_state,u.cell,u.target,u.limits.hp])

func verify_replay(s: Sortie, handoff: Dictionary) -> void:
	var copy:=Sortie.new()
	var trace:=s.battle_trace()
	var played: bool=copy.open(handoff) and Record.run_trace(copy,trace).supported
	check(played and copy.battle_trace()==trace and copy._terminal_choice==s._terminal_choice and snapshot(copy)==snapshot(s),"Fresh trace replay failed")
	copy.close()

func locked(s: Sortie) -> Array:
	return s.units.filter(func(u):return not u.controllable and u.target>=0)

func exercise(c: Campaign, version: int) -> void:
	c.save_version=version
	var handoff:=c.departure()
	check(handoff.get("map02_guard_search",false)==(version>=97),"MAP02 version gate")
	var s:=Sortie.new()
	if not s.open(handoff):
		check(false,"Could not enter MAP02")
		return
	while s._ending_phase=="opening":s.advance_opening(true)
	var party:=s.controlled_units()
	var starting:=party.map(func(u):return [u.cell,u.limits.hp])
	for clock in range(2,1601,2):
		s.tick()
		if version==96:
			if clock==2:
				var acquired:=locked(s)
				check(acquired.size()==44 and acquired.filter(func(u):return u.character_id==412).size()==7,"V96 first-clock targets")
			if clock==1550:check(party.map(func(u):return u.limits.hp)==[0,34,0],"V96 at 1550")
			if s._ending_phase!="active":break
		elif clock in [2,30,60,120,300,600,1000,1550,1600]:
			check(s._ending_phase=="active" and s.elapsed==clock and locked(s).is_empty() and party.map(func(u):return [u.cell,u.limits.hp])==starting,"Unexpected idle acquisition or casualty at %d"%clock)
	if version==96:
		check(s.elapsed==1564 and s._terminal_choice.get("tactical_result_selector")==5,"V96 idle party defeat")
		for i in 4:s.advance_exit()
	else:
		check(s.command_move(4,Vector2i(33,30)),"Rejected actual student move toward the north guards")
		var acquired: Array=[]
		for i in 900:
			s.tick()
			acquired=locked(s)
			if not acquired.is_empty():break
		check(not acquired.is_empty(),"No local target when a student entered sight")
		for guard in acquired:
			var ally:=s.find_unit(guard.target)
			check(guard.target==4 and guard.character_id!=412 and guard.guard_search_count==0 and s.student_orders._in_mask(s,guard.cell,ally.cell,guard.combat.attack_rate),"Guard chose a remote student or skipped its scan interval")
		if not acquired.is_empty():print("Local positive at ",s.elapsed," guard ",acquired[0].instance_id," target ",acquired[0].target)
	verify_replay(s,handoff)
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!=SOURCE:
		printerr("Pass the original week-two save from campaign-v96c-new.")
		quit(2)
		return
	var c:=Campaign.new()
	if not c.load_origin(args[0]):quit(2);return
	for v in [96,97]:exercise(c,v)
	print("MAP02 guard acquisition: ",failures," failures")
	quit(1 if failures else 0)
