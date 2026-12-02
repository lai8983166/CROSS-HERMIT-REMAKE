extends "./verify_sortie_patrol_allocator.gd"
## Native MAP01 order latching, VPT packets and an obstructed local ray on the original school save.

func issue(s: Sortie, goal: Vector2i) -> void:
	for u in s.controlled_units():
		check(not s.walkable(goal,u.movement_type),"Expected obstructed terrain")
		check(s.command_move(u.instance_id,goal),"Obstructed order refused")
		check(s.battle_trace().commands.back().slice(1)==[3,u.instance_id,goal.x,goal.y],"Trace lost the clicked cell")

func work(s: Sortie, u: Dictionary, goal: Vector2i) -> void:
	var order:Dictionary=s.player_ground_orders.orders.get(u.instance_id,{})
	check(order.get("requested_cell")==goal and u.destination==goal,"Working request/goal for %d at %d"%[u.instance_id,s.elapsed])

func blocked(c: Campaign) -> void:
	var s:=session(c,95)
	if not s:check(false,"Could not open V95 MAP01");return
	var party:=s.controlled_units()
	var east:=Vector2i(34,22)
	var center:=Vector2i(31,22)
	to_clock(s,252)
	issue(s,east)
	to_clock(s,254)
	for u in party:work(s,u,east)
	to_clock(s,256)
	for u in party:
		work(s,u,center)
		check(s.player_ground_orders.orders[u.instance_id].ground_legs==[center,east],"Cross-region VPT packet")
	to_clock(s,414)
	check(party.map(func(u):return u.cell)==[Vector2i(32,19),Vector2i(32,19),Vector2i(31,17)],"Original interrupted approach")
	for row in [[452,1],[466,0],[624,2]]:
		to_clock(s,row[0])
		work(s,party[row[1]],east)
	to_clock(s,1450)
	check(party.map(func(u):return u.native_pixel_fp)==[Vector2i(70260596,24513789),Vector2i(70259547,22448260),Vector2i(68208516,23495429)],"First wall stopping feet")
	var west:=Vector2i(28,24)
	var prefix:=Vector2i(29,23)
	issue(s,west)
	to_clock(s,1452)
	for u in party:work(s,u,west)
	to_clock(s,1454)
	for u in party:
		work(s,u,prefix)
		check(s.player_ground_orders.orders[u.instance_id].ground_legs.is_empty(),"Same-region ray unexpectedly emitted more work")
	to_clock(s,1560)
	check(party[2].destination==Vector2i(29,25) and party[1].destination==prefix,"First occupied endpoint search")
	to_clock(s,1566)
	check(party[1].destination==Vector2i(30,24),"Second occupied endpoint search")
	to_clock(s,1670)
	check(party.map(func(u):return u.cell)==[prefix,Vector2i(30,24),Vector2i(29,25)],"Second wall settled cells")
	# Choose a different immediate obstacle from the terrain and region layers.
	var mover:Dictionary=party[0]
	var still:Vector2i=mover.native_pixel_fp
	var wall:=Vector2i(-1,-1)
	for offset:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var neighbor:Vector2i=mover.cell+offset
		if not s.walkable(neighbor,mover.movement_type) and s.player_ground_orders.regions.same_region(mover.cell,neighbor,mover.movement_type):
			wall=neighbor
			break
	check(wall!=Vector2i(-1,-1) and wall!=east and wall!=west,"Distinct adjacent same-region wall")
	check(s.command_move(mover.instance_id,wall),"Adjacent blocked click was not received")
	check(s.battle_trace().commands.back().slice(1)==[3,mover.instance_id,wall.x,wall.y],"Adjacent command trace")
	to_clock(s,1690)
	check(mover.native_pixel_fp==still,"No walkable prefix from current cell")
	check(not s.command_move(mover.instance_id,Vector2i(-1,-1)),"Off-map click")
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!="f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96":quit(2);return
	var c:=Campaign.new()
	if not c.load_origin(args[0]):quit(2);return
	var legacy:=session(c,94)
	if not legacy:quit(2);return
	for u in legacy.controlled_units():check(not legacy.command_move(u.instance_id,Vector2i(34,22)),"Legacy blocked order")
	legacy.close()
	blocked(c)
	print("MAP01 versioned obstructed orders: ",failures," failures")
	quit(1 if failures else 0)
