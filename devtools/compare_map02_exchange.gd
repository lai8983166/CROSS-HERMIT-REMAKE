extends "verify_map02_patrol.gd"
## Report first differences in a live original capture without using it to drive actors.
const ROLES := [3,4,9]

func note(first: Dictionary, key: String, observed: Variant, local: Variant, row: Array, clock: int) -> void:
	if observed==local or first.has(key):return
	first[key]={"read":[row[0],row[1]],"simulation":clock,"original":observed,"remake":local}


func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var source:=ZIPReader.new()
	var campaign:=Campaign.new()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=SOURCE or not campaign.load_origin(args[0]) or source.open(args[1])!=OK:
		quit(2)
		return
	var report: Dictionary=Record.Roles._integers(JSON.parse_string(source.read_file("report.json").get_string_from_utf8()))
	source.close()
	if not report.get("completed",false) or report.before!=report.after or report.save_sha256!=SOURCE or report.get("next",[]).is_empty():
		quit(2)
		return
	var s:=open_battle(campaign)
	if not s:
		quit(2)
		return
	var first:={}
	var compared:=0
	var order:=int(report.order_clock)
	# The original capture only logged the march request. The later observer
	# brackets the strategy click, so report which reconstruction was used.
	var standby:=int(report.get("standby_before",100))
	standby+=standby%2
	if standby<0 or order<=standby or order>=int(report.next[0][0]):
		quit(2)
		return
	for row: Array in report.next:
		while s.elapsed<row[0]:
			if s._ending_phase!="active":
				printerr("Battle stopped before sample ",row[0])
				quit(1)
				return
			if s.elapsed==standby:
				for id in ROLES:check(s.command_student_ai(id,3),"standby")
			if s.elapsed==order+order%2:
				for id in ROLES:check(s.command_move(id,Vector2i(32,118)),"march")
			s.tick()
		# A live read can straddle a clock. Report only single-clock reads
		# on a simulation boundary. Even these may catch a partial update.
		if row[0]!=row[1] or row[0]!=s.elapsed:continue
		compared+=1
		var rolls=s.two_mission.patrol.rolls
		note(first,"random",[row[2],row[3]],[rolls.state,rolls.count],row,s.elapsed)
		for actor: Array in row[4]:
			var slot:int=actor[0]
			var id:int=ROLES[slot] if slot<3 else 1000+slot
			var u:=s.find_unit(id)
			var target:int=ROLES.find(u.target) if u.target in ROLES else u.target-1000 if u.target>=1000 else -1
			note(first,"cell/%d"%slot,actor.slice(1,3),[u.cell.x,u.cell.y],row,s.elapsed)
			if slot>=3:note(first,"target/%d"%slot,actor[3],target,row,s.elapsed)
			note(first,"hp/%d"%slot,actor[6],u.limits.hp,row,s.elapsed)
	print(JSON.stringify({"version":campaign.save_version,"standby":standby,"standby_estimated":not report.has("standby_before"),"order":order,"compared":compared,"first":first}))
	s.close()
	quit(1 if failures or not compared else 0)
