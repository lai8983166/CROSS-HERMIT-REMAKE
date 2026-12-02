extends "./verify_sortie_patrol_allocator.gd"
## Real MAP01 ground orders. The reference is the same-save nativeContact observation.

func contact(c: Campaign, version: int) -> void:
	var s:=session(c,version)
	if not s:check(false,"Could not open MAP01");return
	var current := version>=94
	check(s.player_ground_orders.check_entered_waypoints==current,"Waypoint replay gate")
	var goal:=Vector2i(30,25)
	for row in [[414,Vector2i(31,22)],[1096,Vector2i(32,19)],[1782,Vector2i(31,23)],[2452,goal]]:
		to_clock(s,row[0])
		for unit in s.controlled_units():check(s.command_move(unit.instance_id,row[1]),"Ground order refused")
	var three:=s.find_unit(3)
	var four:=s.find_unit(4)
	var nine:=s.find_unit(9)
	# At native 2472 and 2473 the foot stays at precisely the same 16.16
	# position. At 2473 slot 2 installs the next check before slot 0 arrives.
	to_clock(s,2472)
	var order:Dictionary=s.player_ground_orders.orders[9]
	check(nine.native_pixel_fp==Vector2i(69137699,24561223) and nine.cell==Vector2i(32,23),"Intermediate foot")
	check(three.cell==Vector2i(31,23) and four.cell==goal and nine.path.front()==Vector2i(31,24),"Intermediate/goal occupancy")
	check(order.checked_cursor==(1 if current else 0),"Waypoint check clock")
	check(nine.destination==goal and s._placement_rotation==2,"No reallocation on a free waypoint")
	to_clock(s,2474)
	check(three.cell==Vector2i(31,24) and four.cell==goal,"Following occupant publication")
	if current:
		check(three.destination==Vector2i(31,26) and nine.destination==goal,"Slot 0 reallocates first")
		check(nine.native_pixel_fp==Vector2i(69071787,24574117),"Slot 2 proceeds through checked waypoint")
	else:
		check(three.destination==goal and nine.destination==Vector2i(31,26),"V93 replay placement")
	to_clock(s,2528)
	if current:check(nine.destination==Vector2i(32,25),"Slot 2 reallocates on the subsequent occupied waypoint")
	to_clock(s,3050)
	var expected:=[Vector2i(31,26),goal,Vector2i(32,25)] if current else [Vector2i(32,25),goal,Vector2i(31,26)]
	check(s.controlled_units().map(func(u):return u.cell)==expected,"Three settled cells")
	check(s._placement_rotation==(3+s.placements.size())%5,"Counter changed without a search")
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!="f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96":quit(2);return
	var c:=Campaign.new()
	if not c.load_origin(args[0]):quit(2);return
	for version in [93,94]:contact(c,version)
	print("MAP01 V93/V94 waypoint contact: ",failures," failures")
	quit(1 if failures else 0)
