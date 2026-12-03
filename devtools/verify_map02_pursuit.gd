extends "verify_map02_patrol.gd"
## Group standby and exit click from the original nativeChase capture.
const CHASE := "478e3570c4836e3cc2f86c726d28be2f89dfd9f816e135cdc55dadb926e4dcab"
const CHECKS := [934,936,942,996,1000,1024,1026,1048,1054,1078,1080,1110,1112,1116,1198,1200]

func compare(s: Sortie,sample: Array) -> void:
	var clock:=int(sample[0])
	var patrol=s.two_mission.patrol
	var u:=s.find_unit(1207)
	var a:=s.find_unit(4)
	var work:=String(sample[4][0][0]).hex_decode()
	var student:=String(sample[4][1][0]).hex_decode()
	var record:=String(sample[4][1][1]).hex_decode()
	var reason:=" at %d"%clock
	for pair in [[1207,work],[4,student]]:
		var left: int=pair[1].decode_s16(0x10)
		var total: int=pair[1].decode_s16(0x12)
		for width in [40,48]:
			var expected: int=(left*100/maxi(1,total))*width/100
			check(s.cast_width(pair[0],0,width)==expected,"Recovery gauge %d/%d"%[pair[0],width]+reason)
	check(sample[1]==clock and patrol.rolls.state==sample[2] and patrol.rolls.count==sample[3],"Draw stream"+reason)
	check(u.native_pixel_fp==Vector2i(work.decode_s32(0x2ec),work.decode_s32(0x2f0)),"Pursuit foot"+reason)
	check(u.facing==patrol.Turns.FACINGS[work[0x28a]] and u.guard_search_count==work.decode_s16(0x2d4),"Facing or scan"+reason)
	if work[0x293] in [22,23,24]:check(u.visual=={22:"attack",23:"recover",24:"idle"}[work[0x293]],"Attack pose"+reason)
	check(a.limits.hp==record.decode_u16(0x16) and a.get("heavy_hit_active",false)==(student[0x290]==8),"HP or interruption"+reason)
	if student[0x290]==8:check(a.facing==patrol.Turns.FACINGS[student[0x28a]],"Interrupted facing"+reason)
	# Requests are recorded on a two-clock boundary. Bound the observed
	# student offset to one step and require exact convergence on resumption.
	var delta: Vector2i=(a.native_pixel_fp-Vector2i(student.decode_s32(0x2ec),student.decode_s32(0x2f0))).abs()
	check(delta.x<=2*65536 and delta.y<=65536 and (clock<1116 or delta==Vector2i.ZERO),"Student foot"+reason)

func exercise(c: Campaign,version: int,samples: Dictionary) -> void:
	c.save_version=version
	var s:=open_battle(c)
	if not s:check(false,"Open MAP02");return
	var previous:=Vector2i.ZERO
	for clock in range(2,1201,2):
		if clock==102:
			for id in [3,4,9]:check(s.command_student_ai(id,3),"Standby")
		if clock==134:
			for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"Exit")
		s.tick()
		if version==104:
			if clock==1054:check(s.find_unit(4).limits.hp==74 and s.find_unit(1207).cell==Vector2i(63,45),"V104 old chase")
			continue
		if clock in CHECKS:compare(s,samples[clock])
		var foot: Vector2i=s.two_mission._fixed_foot(s,s.find_unit(4))
		if clock in range(1054,1115):check(foot==previous,"Student moved while interrupted")
		if clock==1116:check(foot!=previous,"Ground order did not resume")
		previous=foot
	replay(s,c)
	if version==105:
		for step in 4000:
			if s._ending_phase=="event20":s.advance_event()
			elif s._ending_phase=="active":s.tick()
			else:break
		check(s._terminal_choice=={"tactical_result_selector":3,"script_sub":5},"Exit no longer reachable")
		print("Exit at ",s.elapsed,", party HP ",s.controlled_units().map(func(u):return u.limits.hp))
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	var source:=ZIPReader.new()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=SOURCE or FileAccess.get_sha256(args[1])!=CHASE or not c.load_origin(args[0]) or source.open(args[1])!=OK:
		printerr("Pass returned.sav and nativeChase.zip")
		quit(2)
		return
	var report: Dictionary=JSON.parse_string(source.read_file("report.json").get_string_from_utf8())
	source.close()
	check(report.save_sha256==SOURCE and report.order_clock==132,"Chase source")
	var samples:={}
	for sample: Array in report.samples:samples[int(sample[0])]=sample
	for version in [104,105]:exercise(c,version,samples)
	print("MAP02 pursuit and replay: ",failures," failures")
	quit(1 if failures else 0)
