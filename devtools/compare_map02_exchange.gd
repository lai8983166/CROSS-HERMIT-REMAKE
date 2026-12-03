extends "verify_map02_patrol.gd"
## Report first differences in a live original capture without using it to drive actors.
const ROLES := [3,4,9]

var previous_difference := {}

func note(first: Dictionary, key: String, observed: Variant, local: Variant, row: Array, clock: int) -> void:
	if observed==local:
		previous_difference.erase(key)
		return
	var sample:={"read":[row[0],row[1]],"simulation":clock,"original":observed,"remake":local}
	if not first.has(key):
		first[key]=sample.duplicate()
		first[key].samples=0
	var entry: Dictionary=first[key]
	entry.samples+=1
	entry.last=clock
	var prior: Dictionary=previous_difference.get(key,{})
	# Never bridge a missing update or count two reads of one clock as a pair.
	if not entry.has("adjacent") and prior.get("simulation",-1)==clock-2 and not prior.is_empty():
		entry.adjacent=[prior,sample]
	previous_difference[key]=sample


# observe_second_exchange writes a clock pair and RNG followed by XOR
# changes to five work slots and their 12-byte vital records per sample.
func exchange_rows(data: PackedByteArray, slots: Array) -> Array:
	const SIZE := 0x520+12
	const STRIDE := 16+5*SIZE
	if slots not in [[0,1,2,206,207],[0,1,2,204,205]] or data.size()%STRIDE!=0:return []
	var previous:=PackedByteArray()
	previous.resize(5*SIZE)
	var result:=[]
	for offset in range(0,data.size(),STRIDE):
		var actors:=[]
		for i in slots.size():
			var base:=i*SIZE
			for field in [0x290,0x293,0x2ec,0x2ed,0x2ee,0x2ef,0x2f0,0x2f1,0x2f2,0x2f3,0x4e7,0x4e8,0x4ee,0x4ef,0x522,0x523]:
				var index:int=base+field
				previous[index]=previous[index]^data[offset+16+index]
			actors.append([slots[i],previous[base+0x4e7],previous[base+0x4e8],
				previous.decode_s16(base+0x4ee),previous[base+0x290],previous[base+0x293],
				previous.decode_s16(base+0x522),[previous.decode_s32(base+0x2ec),previous.decode_s32(base+0x2f0)]])
		result.append([data.decode_u32(offset),data.decode_u32(offset+4),
			data.decode_u32(offset+8),data.decode_u32(offset+12),actors])
	return result


func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var source:=ZIPReader.new()
	var campaign:=Campaign.new()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=SOURCE or not campaign.load_origin(args[0]) or source.open(args[1])!=OK:
		quit(2)
		return
	var report: Dictionary=Record.Roles._integers(JSON.parse_string(source.read_file("report.json").get_string_from_utf8()))
	var fixed_feet:=source.file_exists("changes.bin")
	if fixed_feet:
		report.next=exchange_rows(source.read_file("changes.bin"),report.get("slots",[]))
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
	# The request is first visible in the update which consumed it.
	# Submit before that update, preserving the half-frame in the trace.
	var command_clock:=order-1
	var modes: Array=report.get("modes",[])
	var estimated:=modes.is_empty()
	if estimated:modes=[[report.get("standby_before",100),[3,3,3]]]
	var pending:=modes.duplicate(true)
	var issued:=false
	if command_clock<0 or order>=int(report.next.back()[0]):
		quit(2)
		return
	for row: Array in report.next:
		while s.elapsed<row[0]:
			if s._ending_phase!="active":
				printerr("Battle stopped before sample ",row[0])
				quit(1)
				return
			while not pending.is_empty() and pending.front()[0]<=s.elapsed+2:
				var change: Array=pending.pop_front()
				for i in ROLES.size():
					var id: int=ROLES[i]
					if s.find_unit(id).get("ai_strategy",2)!=change[1][i]:
						check(s.command_student_ai(id,change[1][i]),"strategy")
			if s.elapsed==command_clock-command_clock%2:
				for id in ROLES:
					var cell:=Vector2i(32,118)
					check(s.move_on_second_clock(id,cell) if command_clock%2 else s.command_move(id,cell),"march")
				issued=true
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
			if fixed_feet:
				var foot: Vector2i=s.two_mission._fixed_foot(s,u)
				note(first,"foot/%d"%slot,actor[7],[foot.x,foot.y],row,s.elapsed)
			if slot>=3:note(first,"target/%d"%slot,actor[3],target,row,s.elapsed)
			note(first,"hp/%d"%slot,actor[6],u.limits.hp,row,s.elapsed)
	print(JSON.stringify({"version":campaign.save_version,"modes":modes,"strategy_estimated":estimated,"order":order,"compared":compared,"first":first}))
	s.close()
	quit(1 if failures or not compared or not issued else 0)
