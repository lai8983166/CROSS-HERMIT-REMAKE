extends "verify_map02_patrol.gd"
## Original reads can catch different slots on different sides of an update.
## Check every student's foot and HP, then both pursuers at stable boundaries.
const EXCHANGE := "fc9a9a4bba2ca665f3b50c72d854df6370be95311b6e1dda4d08c1d4f7fd8a8d"
const IDS := [3,4,9,1206,1207]
const BOTH := [900,936,940,1026,1052,1116,1198,1200,1216,1238,1258,1280,1308,1424,1428,1490,1550]
const SIZE := 0x520+12
const STRIDE := 16+5*SIZE

func first_step(c: Campaign) -> void:
	# nativeMarch.zip shows mode 2 throughout. The mouse went down at 121,
	# action 4 entered at 123, and the first nonzero step was at 126.
	var s:=open_battle(c)
	if not s:check(false,"Open march");return
	while s.elapsed<122:s.tick()
	for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"First-clock order")
	s.tick()
	for id in [3,4,9]:
		var u:=s.find_unit(id)
		check(s.two_mission._fixed_foot(s,u)==(u.cell*Vector2i(32,16)+Vector2i(16,8))*65536,"Moved before 126")
	s.tick()
	var feet:=[Vector2i(193919737,18366785),Vector2i(191889408,17349476),Vector2i(191826102,19414482)]
	for i in 3:check(s.find_unit(IDS[i]).native_pixel_fp==feet[i],"First step")
	s.close()

func compare(s: Sortie,data: PackedByteArray) -> void:
	var previous:=PackedByteArray()
	previous.resize(5*SIZE)
	var count:=0
	var seen: Array[int]=[]
	for offset in range(0,data.size(),STRIDE):
		var t:=data.decode_u32(offset)
		for i in IDS.size():
			for field in [0x28a,0x2d4,0x2d5,0x2ec,0x2ed,0x2ee,0x2ef,0x2f0,0x2f1,0x2f2,0x2f3,0x4ee,0x4ef,0x522,0x523]:
				var index: int=i*SIZE+field
				previous[index]^=data[offset+16+index]
		if t%2 or data.decode_u32(offset+4)!=t:continue
		while s.elapsed<t and s._ending_phase=="active":s.tick()
		if s.elapsed!=t:check(false,"Stopped before %d"%t);return
		count+=1
		var patrol=s.two_mission.patrol
		if t in BOTH:
			seen.append(t)
			check(patrol.rolls.state==data.decode_u32(offset+8) and patrol.rolls.count==data.decode_u32(offset+12),"Draw stream at %d"%t)
		for i in IDS.size():
			var base:=i*SIZE
			var u:=s.find_unit(IDS[i])
			var where:=" at %d for %d"%[t,IDS[i]]
			check(u.limits.hp==previous.decode_s16(base+0x522),"HP"+where)
			check(u.facing==patrol.Turns.FACINGS[previous[base+0x28a]],"Facing"+where)
			if i>=3:
				var slot:=previous.decode_s16(base+0x4ee)
				check(u.target==(-1 if slot<0 else IDS[slot]),"Target"+where)
				if t not in BOTH:continue
				check(u.guard_search_count==previous.decode_s16(base+0x2d4),"Search"+where)
			check(u.native_pixel_fp==Vector2i(previous.decode_s32(base+0x2ec),previous.decode_s32(base+0x2f0)),"Foot"+where)
	check(count==326 and seen==BOTH,"Missing original reads")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	var z:=ZIPReader.new()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=SOURCE or FileAccess.get_sha256(args[1])!=EXCHANGE or not c.load_origin(args[0]) or z.open(args[1])!=OK:
		printerr("Pass returned.sav and nativeExchange.zip")
		quit(2)
		return
	var report: Dictionary=JSON.parse_string(z.read_file("report.json").get_string_from_utf8())
	var data:=z.read_file("changes.bin")
	z.close()
	check(report.save_sha256==SOURCE and report.completed and report.before==report.after and data.size()==651*STRIDE,"Original exchange")
	c.save_version=106
	first_step(c)
	var s:=open_battle(c)
	if not s:quit(2);return
	# Request visible at 130, the second clock of the update after 128.
	while s.elapsed<int(report.order_clock)-2:s.tick()
	s._accumulator=0.75/float(s.catalog.interaction.logic_hz)
	for id in [3,4,9]:check(s.move_from_canvas(id,Vector2i(32,118)),"March")
	s._accumulator=0
	compare(s,data)
	check(Campaign._valid_departure_trace(s.battle_trace(),c.departure()),"Campaign admission")
	replay(s,c)
	c.save_version=105
	check(not Campaign._valid_departure_trace(s.battle_trace(),c.departure()),"Legacy accepted a second-clock command")
	s.close()
	print("MAP02 exchange and replay: ",failures," failures")
	quit(1 if failures else 0)
