extends "verify_map02_patrol.gd"
## Use the confirmed strategy switch and march as the only inputs.
const MARCH := "f61be08dadf41955d5245c94a0139dc226c6ea0c54b314967c4d4fec7c211132"
const SIZE := 0x520+12
const STRIDE := 16+5*SIZE
const CHECKS := [1416,1418,1420,1448,1468,1470,1472,1474,1476,1500,1550]

func checkpoints(data: PackedByteArray) -> Dictionary:
	var previous:=PackedByteArray()
	previous.resize(SIZE)
	var hp:=0
	var result:={}
	for offset in range(0,data.size(),STRIDE):
		var t:=data.decode_u32(offset)
		hp^=data.decode_u16(offset+16+0x522)
		var base:=offset+16+4*SIZE
		for field in [0x28a,0x290,0x293,0x2d4,0x2d5,0x2ec,0x2ed,0x2ee,0x2ef,0x2f0,0x2f1,0x2f2,0x2f3,0x4ee,0x4ef]:
			previous[field]^=data[base+field]
		if t in CHECKS and t==data.decode_u32(offset+4):
			result[t]=[previous.duplicate(),hp,data.decode_u32(offset+8),data.decode_u32(offset+12)]
	return result

func compare(s: Sortie,row: Array) -> void:
	var w: PackedByteArray=row[0]
	var u:=s.find_unit(1207)
	var p=s.two_mission.patrol
	var where:=" at %d"%s.elapsed
	check(s.find_unit(3).limits.hp==row[1],"Student HP"+where)
	check(p.rolls.state==row[2] and p.rolls.count==row[3],"Random stream"+where)
	check(u.target==[3,4,9][w.decode_s16(0x4ee)] and u.guard_search_count==w.decode_s16(0x2d4),"Target and scan"+where)
	check(u.native_pixel_fp==Vector2i(w.decode_s32(0x2ec),w.decode_s32(0x2f0)),"Foot"+where)
	check(u.facing==p.Turns.FACINGS[w[0x28a]],"Facing"+where)
	if w[0x290]==2:check(u.visual=="idle" and not s.phases.has(1207),"Waiting"+where)
	if w[0x290]==6 and w[0x293] in [22,23]:
		check(u.visual==("attack" if w[0x293]==22 else "recover"),"Strike"+where)

func exercise(c: Campaign,rows: Dictionary) -> void:
	var s:=open_battle(c)
	if not s:check(false,"Open MAP02");return
	while s.elapsed<CHECKS.back() and s._ending_phase=="active":
		if s.elapsed==134:
			for id in [3,4,9]:check(s.command_student_ai(id,3),"Standby")
		if s.elapsed==210:
			for id in [3,4,9]:check(s.move_on_second_clock(id,Vector2i(32,118)),"March")
		s.tick()
		if c.save_version==107 and rows.has(s.elapsed):compare(s,rows[s.elapsed])
		if s.elapsed==1448 and c.save_version==106:
			check(s.find_unit(3).limits.hp==101 and s.find_unit(1207).target==3,"Preserve V106")
	check(s.elapsed==CHECKS.back(),"Reached last observation")
	replay(s,c)
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	var z:=ZIPReader.new()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=SOURCE or FileAccess.get_sha256(args[1])!=MARCH or not c.load_origin(args[0]) or z.open(args[1])!=OK:
		printerr("Pass returned.sav and confirmedMarch.zip")
		quit(2)
		return
	var report: Dictionary=Record.Roles._integers(JSON.parse_string(z.read_file("report.json").get_string_from_utf8()))
	var rows:=checkpoints(z.read_file("changes.bin"))
	z.close()
	check(report.completed and report.before==report.after and report.save_sha256==SOURCE and report.modes.back()==[136,[3,3,3]] and report.order_clock==212,"Original march")
	check(rows.keys()==CHECKS,"Missing checkpoints")
	for version in [106,107]:
		c.save_version=version
		exercise(c,rows)
	print("MAP02 lost sight and replay: ",failures," failures")
	quit(1 if failures else 0)
