extends SceneTree
const Campaign := preload("res://sim/school_native_campaign.gd")
const Ledger := preload("res://sim/school_sortie_record.gd")
const Sortie := Ledger.Sortie
const Record := Ledger.Record
const OldSchool := preload("res://sim/tests/test_school_sortie_session.gd")
var failures:=0

func check(ok:bool, what:String) -> bool:
	if not ok:printerr(what);failures+=1
	return ok

func start(h:Dictionary) -> Sortie:
	var s:=Sortie.new()
	if not check(s.open(h),"Cannot open sortie"):return s
	while s._ending_phase=="opening":s.advance_opening(true)
	return s

func place(unit:Dictionary, cell:Vector2i) -> void:
	unit.cell=cell
	unit.from_cell=cell
	unit.move_started_frame=-100000
	unit.erase("native_pixel_fp")

func encounter(h:Dictionary,mode:int) -> void:
	var s:=start(h)
	if not s.ready:return
	var archer:=s.find_unit(4)
	var enemy:=s.find_unit(1233)
	var ally:=s.find_unit(3)
	var home:=Vector2i(58,76)
	# Isolate one real opponent and a spotter on MAP02's walkable vertical road.
	s.units=[archer,ally,enemy]
	place(archer,home)
	place(enemy,home+Vector2i(0,archer.combat.attack_range+2))
	place(ally,home+Vector2i(0,22))
	check(not s.can_command_student_ai(enemy.instance_id),"Hostile accepted a student preference")
	if mode!=2:check(s.command_student_ai(4,mode),"MAP02 change to mode %d"%mode)
	s.elapsed=30
	s.student_orders.advance(s)
	if mode in [0,1]:
		check(archer.target==enemy.instance_id,"Mobile strategy did not acquire opponent")
		place(enemy,home+Vector2i(0,33))
		var route:=s._attack_path(archer,enemy)
		if check(not route.is_empty(),"Missing pursuit"):
			check(s.student_orders._in_mask(s,home,route.back(),archer.combat.attack_rate)==(mode==1),"Defensive boundary")
			check(s.student_orders._in_mask(s,enemy.cell,route.back(),archer.combat.attack_range)==(mode==0),"Offensive firing position")
		place(ally,home)
		s.student_orders.advance(s)
		check(archer.target<0,"Lost allied sight")
	else:
		check(archer.target<0,"Stationary/standby acquired beyond reach")
		place(enemy,home+Vector2i.DOWN)
		s.student_orders.advance(s)
		check((archer.target==enemy.instance_id)==(mode==2),"Stationary attack / standby exclusion")
	s.close()

func replay(h:Dictionary,legacy:bool) -> void:
	var s:=start(h)
	if not s.ready:return
	check(s.command_student_ai(4,0) and s.command_student_ai(4,1),"Individual strategy changes")
	var archer:=s.find_unit(4)
	check(archer.ai_base==archer.cell and s.set_party_standby(true),"Set group standby")
	check(s.command_student_ai(4,2) and not archer.has("standby_idle_ticks") and s.find_unit(3).has("standby_idle_ticks"),"Individual standby override")
	check(s.set_party_standby(true) and s.set_party_standby(false),"Repeat mixed group / release to offensive")
	s.paused=true
	var clock:=s._trace_clock
	s.tick()
	check(s._trace_clock==clock,"Pause advanced strategy")
	s.paused=false
	s.tick()
	var trace:=s.battle_trace()
	check(trace.commands.filter(func(r):return r[1]==16).size()==3 and trace.commands.filter(func(r):return r[1]==18).size()==3,"One row per command")
	if legacy:
		check(Ledger.valid_trace(trace,h.date,h.prepared.adventure_id),"Postbattle ledger refused strategy")
		check(not Record.valid_trace(trace),"Fifth-week ledger accepted sortie opcode")
		var corrupt:Dictionary=trace.duplicate(true)
		corrupt.commands.append([trace.ticks,18,1249,0])
		check(not Ledger.valid_trace(corrupt,h.date,h.prepared.adventure_id),"NPC admitted to postbattle strategy row")
	else:
		check(Campaign._valid_departure_trace(trace,h),"Native ledger rejected mixed commands")
		var corrupt:Dictionary=trace.duplicate(true)
		corrupt.commands.append([trace.ticks,18,32,0])
		check(not Campaign._valid_departure_trace(corrupt,h),"Undeployed native student admitted")
	var again:=Sortie.new()
	check(again.open(h) and Record.run_trace(again,trace).supported and again.battle_trace()==trace,"Independent command replay")
	for u in s.controlled_units():
		var ref:=again.find_unit(u.instance_id)
		check(ref.get("ai_strategy")==u.get("ai_strategy") and ref.get("ai_base")==u.get("ai_base") and ref.cell==u.cell,"Replayed student state")
	s.close();again.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	if args.size()!=1 or not c.load_origin(args[0]) or c.departure().prepared.adventure_id!=2:quit(2);return
	for mode in 4:encounter(c.departure(),mode)
	replay(c.departure(),false)
	for version in [89,90]:
		c.save_version=version
		var h:=c.departure()
		var s:=start(h)
		check(not s.command_student_ai(4,0),"Old MAP02 accepted new command")
		check(not Campaign._valid_departure_trace({"version":1,"ticks":0,"overflow":false,"commands":[[0,18,4,0]]},h),"Old MAP02 accepted new trace")
		s.close()
	replay(OldSchool.new().handoff(17),true)
	print("MAP02 four strategy modes, v89/90 boundaries, v91 and traditional postbattle command replay: ",failures," failures")
	quit(1 if failures else 0)
