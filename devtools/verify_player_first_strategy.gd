extends SceneTree
## MAP01 individual AI. Only the combat examples reposition actors; command
## replay runs from the original first-week save with unmodified positions.
const Sortie := preload("res://sim/school_sortie_session.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
const Record := preload("res://sim/school_battle_record.gd")
var campaign:=Campaign.new()
var failures:=0


func check(condition: bool, detail: String) -> void:
	if not condition:
		printerr(detail)
		failures+=1


func start(current:=true) -> Sortie:
	var s:=Sortie.new()
	var departure:=campaign.departure()
	if not current:departure.erase("map01_student_ai")
	check(s.open(departure),"First-week sortie initialization")
	while s._ending_phase=="opening":s.advance_opening(true)
	return s


func place(unit: Dictionary, cell: Vector2i) -> void:
	unit.cell=cell
	unit.from_cell=cell
	unit.move_started_frame=-100000
	unit.path=[]
	unit.destination=Vector2i(-1,-1)


func advance(s: Sortie, ticks: int) -> void:
	for i in range(0,ticks,2):
		while s._ending_phase=="event20":s.advance_event()
		s.tick()


func test_opponent(mode: int) -> void:
	var s:=start()
	var archer:=s.find_unit(4)
	var enemy: Dictionary=s.enemies()[0]
	var home:=Vector2i(31,15)
	place(archer,home)
	place(enemy,home+Vector2i(0,14))
	enemy.wait_until=10000
	check(s._distance(archer,enemy)>archer.combat.attack_range and
		s._distance(archer,enemy)<=archer.combat.attack_rate,"Opponent inside archer sight, beyond weapon")
	if mode!=2:check(s.command_student_ai(4,mode),"First mode change %d" % mode)
	check(not s.command_student_ai(4,mode),"Identical mode ignored")
	advance(s,30)
	if mode<=1:
		check(archer.target==enemy.instance_id and (not archer.path.is_empty() or archer.cell!=home),
			"Mode %d acquired and pursued visible opponent" % mode)
		# The opponent leaves the archer's personal sight. A second student
		# can still see it. Native defensive pursuit cannot leave its base mask.
		place(enemy,home+Vector2i(0,38))
		place(s.find_unit(3),enemy.cell+Vector2i(6,0))
		var route:=s._attack_path(archer,enemy)
		check(not route.is_empty(),"Pursuit produced an actual route")
		if not route.is_empty():
			var endpoint:=route.back() as Vector2i
			if mode==1:
				check(archer.ai_base==home and s.one_mission._in_mask(s,home,endpoint,archer.combat.attack_rate) and
					not s.one_mission._in_mask(s,endpoint,enemy.cell,archer.combat.attack_range),"Defensive route stops at guard area")
			else:
				check(not s.one_mission._in_mask(s,home,endpoint,archer.combat.attack_rate) and
					s.one_mission._in_mask(s,endpoint,enemy.cell,archer.combat.attack_range),"Offensive route reaches firing range beyond base")
		var before: Vector2i=archer.cell
		advance(s,48)
		check(archer.cell!=before and archer.get("ai_target")==enemy.instance_id,
			"Mode %d actually advanced on opponent visible to an ally" % mode)
		place(enemy,Vector2i(6,5))
		advance(s,2)
		check(archer.target==-1 and archer.path.is_empty(),"Pursuit ended after allied sight loss")
	else:
		check(archer.cell==home and archer.target==-1,"Mode %d stayed put outside firing range" % mode)
		place(enemy,home+Vector2i(0,6))
		advance(s,30)
		if mode==2:
			check(archer.cell==home and s.phases.get(4,{}).get("target")==enemy.instance_id,"Stationary archer fired in range")
		else:
			check(archer.cell==home and archer.target==-1 and not s.phases.has(4),"Standby ignored nearby opponent")
			var destination:=home+Vector2i(0,2)
			check(s.command_move(4,destination),"Standby accepts manual move")
			advance(s,92)
			check(archer.cell==destination and archer.target==-1,"Standby completed manual move")
	check(s.find_unit(3).get("ai_strategy",2)==2 and s.find_unit(9).get("ai_strategy",2)==2,
		"Individual strategy preserved both teammates")


func test_healer() -> void:
	var s:=start()
	var healer:=s.find_unit(9)
	var archer:=s.find_unit(4)
	var mage:=s.find_unit(3)
	place(healer,Vector2i(31,18))
	place(archer,Vector2i(31,25))
	archer.limits.hp=archer.limits.hp_max/2
	mage.limits.hp=mage.limits.hp_max*80/100
	check(s.one_mission._pick_student_target(s,healer,2)==4,"Healer prefers lowest HP percent within weapon range")
	healer.limits.hp=1
	check(s.one_mission._pick_student_target(s,healer,2)==9,"Healer can target herself")
	for unit in [healer,archer,mage]:unit.limits.hp=unit.limits.hp_max-1
	check(s.one_mission._pick_student_target(s,healer,2)==-1,"Slight injuries above 90 percent ignored")


func test_replay() -> void:
	var s:=start()
	var actor:=s.find_unit(9)
	var destination:=Vector2i(31,27)
	check(s.command_student_ai(9,0) and s.command_student_ai(9,1) and actor.ai_base==actor.cell,
		"Defensive base initialized from player position")
	check(s.command_move(9,destination) and actor.ai_base==destination,"Manual guard order sets new base")
	check(s.command_student_ai(4,0) and s.command_student_ai(9,2) and s.command_student_ai(9,3),"Per-actor mode sequence")
	check(not s.command_student_ai(9,3) and not s.command_student_ai(1249,0) and not s.command_student_ai(9,4),"Reject duplicates and invalid actor/mode")
	advance(s,180)
	var trace:=s.battle_trace()
	var strategy: Array=trace.commands.filter(func(row):return row[1]==18)
	check(strategy.map(func(row):return row.slice(1))==[[18,9,0],[18,9,1],[18,4,0],[18,9,2],[18,9,3]],"Recorded exactly five individual transitions")
	check(Campaign._valid_trace(trace,false,true,true) and not Campaign._valid_trace(trace,false,true,false)
		and not Campaign._valid_trace(trace,false,false,false),"Save/version trace boundary")
	var fresh:=Sortie.new()
	check(fresh.open(campaign.departure()) and Record.run_trace(fresh,trace).supported and fresh.battle_trace()==trace,"Independent recording replay")
	for id in [3,4,9]:
		var actual:=fresh.find_unit(id)
		var expected:=s.find_unit(id)
		check(actual.get("ai_strategy",2)==expected.get("ai_strategy",2) and actual.get("ai_base")==expected.get("ai_base")
			and actual.cell==expected.cell and actual.limits==expected.limits,"Replayed member %d" % id)
	check(not start(false).command_student_ai(9,0),"Older first-week campaign preserves previous simulation")


func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not campaign.load_origin(args[0]):quit(2);return
	for mode in 4:test_opponent(mode)
	test_healer()
	test_replay()
	print("MAP01 individual AI modes, offensive movement, guard radius, stationary attack, standby, healer and replay: ",failures," failures")
	quit(0 if failures==0 else 1)
