extends "verify_map02_patrol.gd"
## Keep the live draw stream independent of the isolated 483 damage check.
const MARCH := "7801680ebd72cb2d3d5a4d38f355b56c582fd7b49b67457d2cc7e2795d9ddfa0"
const SIZE := 0x520+12
const STRIDE := 16+5*SIZE
const CHECKS := [80,1600,1620,1684,1686,1690,1776,1778,1780,1792,1822,1972,1974,2050,2052,2054,2066,2094,2100]

func exercise(c: Campaign,data: PackedByteArray) -> void:
	var s:=open_battle(c)
	if not s:check(false,"Open MAP02");return
	var patrol=s.two_mission.patrol
	var guard:=s.find_unit(1204)
	var archer:=s.find_unit(4)
	if c.save_version==107:
		while s.elapsed<122:s.tick()
		for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"March")
		while s.elapsed<1620:s.tick()
		check(guard.target==4 and patrol.sentries.is_empty(),"V107 early acquisition")
		replay(s,c)
		s.close()
		return
	check(patrol.sentries.keys()==[1204],"Stationary mode-2 template")
	var w:=PackedByteArray()
	w.resize(SIZE)
	var seen: Array[int]=[]
	var compared:=0
	var before:=0
	var queued:=0
	for offset in range(0,data.size(),STRIDE):
		var t:=data.decode_u32(offset)
		var base:=offset+16+3*SIZE
		for field in [0x28a,0x290,0x293,0x2d4,0x2d5,0x2ec,0x2ed,0x2ee,0x2ef,0x4ee,0x4ef,0x2f0,0x2f1,0x2f2,0x2f3]:
			w[field]^=data[base+field]
		queued^=data.decode_u16(offset+16+SIZE+0xf2)
		if t==1791:check(queued==65536-10,"Original packet precedes HP update")
		if t==1790:
			var separate:=preload("res://sim/school_native_battle_rng.gd").new()
			separate.state=data.decode_u32(offset+8)
			var isolated: Vector2i=patrol.pursuit.sentry_hit(s._packet(guard),s._packet(archer),separate)
			check(isolated==Vector2i(10,2) and separate.count==1,"Isolated original damage %s"%isolated)
		if t%2 or t!=data.decode_u32(offset+4):continue
		while s.elapsed<t and s._ending_phase=="active":
			if s.elapsed==122:
				for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"March")
			s.tick()
		if s.elapsed!=t:check(false,"Stopped at %d"%s.elapsed);break
		compared+=1
		var where:=" at %d"%t
		var slot:=w.decode_s16(0x4ee)
		check(guard.target==(-1 if slot<0 else [3,4,9][slot]),"Target"+where)
		check(guard.facing==patrol.Turns.FACINGS[w[0x28a]],"Facing"+where)
		check(s.two_mission._fixed_foot(s,guard)==Vector2i(w.decode_s32(0x2ec),w.decode_s32(0x2f0)),"Stationary foot"+where)
		if t==1790:before=archer.limits.hp
		if t==1792:
			check(before>archer.limits.hp and s.events.back().attacker==1204,"Impact")
			print("Live 483 damage ",before-archer.limits.hp,", original 10, draws ",patrol.rolls.count," vs ",data.decode_u32(offset+12))
		if t not in CHECKS:continue
		seen.append(t)
		check(guard.guard_search_count==w.decode_s16(0x2d4),"Search age"+where)
		if w[0x290]==6 and w[0x293] in [22,23]:
			check(guard.visual==("attack" if w[0x293]==22 else "recover"),"Action"+where)
		else:check(guard.visual=="idle","Waiting"+where)
	check(compared==994 and seen==CHECKS,"Missing reads")
	replay(s,c)
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	var z:=ZIPReader.new()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=SOURCE or FileAccess.get_sha256(args[1])!=MARCH or not c.load_origin(args[0]) or z.open(args[1])!=OK:
		printerr("Pass returned.sav and marchLater.zip")
		quit(2)
		return
	var report: Dictionary=Record.Roles._integers(JSON.parse_string(z.read_file("report.json").get_string_from_utf8()))
	var data:=z.read_file("changes.bin")
	z.close()
	check(report.completed and report.before==report.after and report.save_sha256==SOURCE and report.order_clock==123 and report.slots==[0,1,2,204,205],"Original march")
	for version in [108,107]:
		c.save_version=version
		exercise(c,data)
	print("MAP02 stationary guard and replay: ",failures," failures")
	quit(1 if failures else 0)
