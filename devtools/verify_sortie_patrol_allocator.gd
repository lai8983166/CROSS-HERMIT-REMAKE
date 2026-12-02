extends SceneTree
## MAP01 allocator gates and the first uncommanded patrol collision on the original school save.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")

class Observed extends Sortie:
	var placements := []
	func _select_free_cell(center: Vector2i, radius: int, mode: int, blocked: Dictionary) -> Vector2i:
		var before := _placement_rotation
		var owner := find_unit(1243)
		var chosen := super(center,radius,mode,blocked)
		placements.append([elapsed, before, _placement_rotation, center, radius, mode,
			blocked.has(center), chosen, blocked.has(chosen), owner.get("cell",Vector2i(-1,-1))])
		return chosen

var failures := 0

func check(ok: bool, reason: String) -> void:
	if not ok:
		printerr(reason)
		failures+=1

func session(c: Campaign, version: int) -> Observed:
	c.save_version=version
	var handoff:=c.departure()
	check(handoff.has("map01_route_patrol")==(version>=93), "Wrong save version gate")
	var s:=Observed.new()
	if not s.open(handoff):return null
	while s._ending_phase=="opening":s.advance_opening(true)
	return s

func to_clock(s: Sortie, clock: int) -> void:
	while s.elapsed<clock:
		while s._ending_phase=="event20":s.advance_event()
		if s._ending_phase!="active":check(false,"Unexpected battle result");return
		s.tick()

func idle(c: Campaign, version: int) -> void:
	var s:=session(c,version)
	if not s:check(false,"Could not open idle MAP01");return
	var initial: Array=s.controlled_units().map(func(u):return u.cell)
	var baseline: Array=s.battle_trace().commands
	var initial_counter:=s._placement_rotation
	check(initial_counter==3, "Starting placement did not come from actual departure")
	to_clock(s,1110)
	check(initial==s.controlled_units().map(func(u):return u.cell) and s.battle_trace().commands==baseline,
		"Idle check must not move or command the students")
	if version==92:
		check(s.placements.is_empty() and s._placement_rotation==initial_counter, "Legacy idle allocation changed")
	else:
		check(s.placements.size()==1,"Expected only the first uncommanded search")
		if not s.placements.is_empty():
			var row: Array=s.placements[0]
			check(row[0]>=1104 and row[0]<=1110,"First uncommanded search outside the measured interval")
			check(row.slice(1)==[3,4,Vector2i(19,73),31,0,true,Vector2i(21,73),false,Vector2i(19,73)],
				"First native patrol collision did not consume one genuine free-cell search: %s"%[row])
			var mover:=s.find_unit(1242)
			check(mover.destination==row[7] and s.player_ground_orders.orders[1242].requested_cell==row[3],
				"Slot 242 lost its requested waypoint or failed to take the free cell")
	s.close()

func rallies(c: Campaign, version: int) -> void:
	var s:=session(c,version)
	if not s:check(false,"Could not open rally MAP01");return
	var disputed: Array=[Vector2i(31,23),Vector2i(33,23),Vector2i(32,24)] if version==92 else [Vector2i(31,23),Vector2i(31,25),Vector2i(33,23)]
	var rows:=[[414,Vector2i(31,22),1000,[Vector2i(33,22),Vector2i(31,22),Vector2i(31,24)]],
		[1096,Vector2i(32,19),1670,[Vector2i(32,21),Vector2i(32,19),Vector2i(33,20)]],
		[1782,Vector2i(31,23),2400,disputed]]
	for row: Array in rows:
		to_clock(s,row[0])
		for u in s.controlled_units():check(s.command_move(u.instance_id,row[1]),"Rejected common rally command")
		to_clock(s,row[2])
		check(row[3]==s.controlled_units().map(func(u):return u.cell),"v%d rally to %s"%[version,row[1]])
	check(s._placement_rotation==(3+s.placements.size())%5,"Allocator changed without a search")
	for placement: Array in s.placements:
		check(placement[2]==(placement[1]+1)%5 and placement[6] and not placement[8],
			"Expected one blocked request and a genuinely free replacement")
	print("MAP01 v",version," searches ",s.placements.size()," counter ",s._placement_rotation)
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!="f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96":quit(2);return
	var c:=Campaign.new()
	if not c.load_origin(args[0]):quit(2);return
	for version in [92,93]:
		idle(c,version)
		rallies(c,version)
	print("Original allocator and versioned patrol: ",failures," failures")
	quit(1 if failures else 0)
