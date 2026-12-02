extends "./verify_sortie_patrol_allocator.gd"
## 470840 changes the working goal while 47D830 can still read the coarse region packet.

func blocked_middle(c: Campaign, version: int) -> void:
	var s:=session(c,version)
	if not s:check(false,"Could not open MAP01");return
	var center:=Vector2i(31,22)
	var wall:=Vector2i(34,22)
	var mover:=s.find_unit(3)
	var holder:=s.find_unit(4)
	var idle:=s.find_unit(9)
	var idle_start:Vector2i=idle.cell
	check(s.player_ground_orders.keep_coarse_replacement==(version>=96),"Versioned movement")
	check(s.command_move(4,center),"Could not station the first student")
	to_clock(s,500)
	check(holder.cell==center and holder.path.is_empty(),"Waypoint holder did not arrive")
	check(s.command_move(3,wall),"Could not issue cross-region order")
	to_clock(s,504)
	var orders:=s.player_ground_orders.orders
	var remaining:Array=orders[3].ground_legs.duplicate()
	check(remaining==[center,wall] and mover.destination==center,"Initial VPT packet")
	to_clock(s,764)
	check(holder.cell==center and mover.destination==Vector2i(33,22) and orders[3].requested_cell==center,"First contested waypoint")
	if version>=96:check(orders[3].ground_legs==remaining,"Reallocation discarded remaining VPT entries")
	else:check(not orders[3].has("ground_legs"),"Legacy V95 reallocation changed")
	to_clock(s,820)
	if version>=96:
		check(mover.destination==wall and orders[3].requested_cell==wall and orders[3].ground_legs.is_empty(),"Remaining packet did not restore the wall request")
	else:
		check(mover.destination==Vector2i(33,22) and orders[3].requested_cell==center,"V95 replacement path")
	to_clock(s,920)
	check(mover.path.is_empty() and holder.cell==center and idle.cell==idle_start,"Uncommanded units or incomplete movement")
	var moves:Array=s.battle_trace().commands.filter(func(row):return row[1]==3)
	check(moves.map(func(row):return row.slice(1))==[[3,4,center.x,center.y],[3,3,wall.x,wall.y]],"Injected command")
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!="f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96":quit(2);return
	var c:=Campaign.new()
	if not c.load_origin(args[0]):quit(2);return
	for version in [95,96]:blocked_middle(c,version)
	print("MAP01 V95/V96 contested coarse waypoint: ",failures," failures")
	quit(1 if failures else 0)
