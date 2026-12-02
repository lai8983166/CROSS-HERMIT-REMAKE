extends SceneTree
## Accept the original MAP01, 02, 03, 31, 44 school saves in that order.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")
const Record := preload("res://sim/school_battle_record.gd")
var failures := 0

func check(ok:bool, message:String) -> bool:
	if not ok:
		printerr(message)
		failures+=1
	return ok

func gather(s:Sortie, goal:Vector2i, shared:bool) -> void:
	var team:=s.controlled_units()
	for u in team:
		if not check(s.command_move(u.instance_id,goal),"MAP02 rejected group move to %s"%goal):return
	for tick in 400:
		s.tick()
		if team.all(func(u):return u.path.is_empty()):break
	var occupied:Dictionary={}
	for u in team:
		check(u.path.is_empty() and u.cell==u.destination,"MAP02 did not finish move")
		occupied[u.cell]=true
	check(occupied.has(goal) and occupied.size()==(team.size() if shared else 1),"MAP02 unexpected final cells %s"%[occupied.keys()])
	print("MAP02 ",goal," -> ",team.map(func(u):return u.cell))

func check_map44_preview(s:Sortie) -> void:
	for mover in s.controlled_units():
		for ally in s.controlled_units():
			var distance:int=mover.cell.distance_squared_to(ally.cell)
			if distance==0 or distance>4:continue
			if not s.command_move(mover.instance_id,ally.cell):continue
			var orders:=s.player_ground_orders
			var order:Dictionary=orders.orders[mover.instance_id]
			for clock in 160:
				if mover.path.size()<=1 or mover.destination!=ally.cell:break
				orders._advance(s,mover,orders.orders,1)
			if not orders.orders.has(mover.instance_id) or mover.path.size()!=1 or mover.path[0]!=ally.cell:continue
			order=orders.orders[mover.instance_id]
			orders._advance(s,mover,orders.orders,order.delay)
			var before:=s._placement_rotation
			var foot:=s.map44_attack._fixed_position(mover)
			check(orders.position_at_search(s,mover,2)==foot and s._placement_rotation==before,"MAP44 sight preview consumed the live placement")
			orders.advance(s,mover)
			check(s._placement_rotation==(before+1)%5 and mover.destination!=ally.cell,"MAP44 live player order did not reselect")
			return
	check(false,"MAP44 lacked an adjacent player pair")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var scenes:=[1,2,3,31,44]
	if args.size()!=scenes.size():quit(2);return
	var data:=OS.get_environment("CROSS_HERMIT_DATA")
	if data.is_empty():data=ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	var common:=FileAccess.get_file_as_bytes(data.path_join("TACTICS/MAPCOM.BIN"))
	if common.size()!=69368:quit(2);return
	var terrain_at:=common.decode_u32(12)
	var graphs:=Sortie.Map44Move.Regions.new()
	for i in scenes.size():
		var scene:int=scenes[i]
		var campaign:=Campaign.new()
		if not check(campaign.load_origin(args[i]) and campaign.save_version==90,"Missing or invalid SAVE"):continue
		for version in [89,90]:
			campaign.save_version=version
			var h:=campaign.departure()
			if not check(h.get("prepared",{}).get("adventure_id")==scene and h.has("native_ground_orders")==(version==90),"Wrong departure gate"):continue
			var s:=Sortie.new()
			if not check(s.open(h),"Cannot open MAP%d"%scene):continue
			var dims:=Vector2i(s.field_width,s.field_height)
			if version==90:
				var source:=data.path_join("TACTICS/MAP/MAP%02d"%scene)
				var bin:=FileAccess.get_file_as_bytes(source+".BIN")
				check(bin.size()==16+6*dims.x*dims.y and bin.decode_u16(4)==dims.x and bin.decode_u16(6)==dims.y,"BIN dimensions")
				var cells_match:=true
				for pos in s.catalog.cells.size():
					for layer in 3:
						if s.catalog.cells[pos][layer]!=bin.decode_u16(16+6*pos+2*layer):cells_match=false
					var terrain:=bin.decode_u16(16+6*pos)
					for mode in 5:
						var rate:=common.decode_s32(terrain_at+76*terrain+16*(mode%4)+12)
						if mode<4 and Sortie.January.terrain_rates[terrain][mode]!=rate:cells_match=false
						if s.catalog.passability[mode][pos]!=int(mode==4 or rate!=0):cells_match=false
				check(cells_match,"MAP%d original terrain"%scene)
				check(graphs.load_scene(scene,dims) and graphs.data==FileAccess.get_file_as_bytes(source+".VPT"),"MAP%d VPT"%scene)
				check(s.player_ground_orders.regions.data==graphs.data,"Session bound a different region graph")
			else:
				check((s.player_ground_orders!=null)==(scene in [1,44]),"v89 MAP%d movement changed"%scene)
			while s._ending_phase=="opening":s.advance_opening(true)
			var team:=s.controlled_units()
			check(s._accept_occupied_goal(team[0])==(version==90 or scene==1),"Occupied admission MAP%d v%d"%[scene,version])
			if scene==2:
				var origin:=Vector2i(s.catalog.origin[0],s.catalog.origin[1])
				gather(s,origin+Vector2i(-1,1),version==90)
				gather(s,origin+Vector2i(1,2),version==90)
				var trace:=s.battle_trace()
				var replay:=Sortie.new()
				check(replay.open(h) and Record.run_trace(replay,trace).supported and replay.battle_trace()==trace,"MAP02 replay")
				for u in team:
					var other:=replay.find_unit(u.instance_id)
					check(other.cell==u.cell and replay.position(other)==s.position(u),"MAP02 replay endpoint")
				replay.close()
			elif version==90:
				var u:Dictionary=team.back() if scene==31 else team.front()
				for direction in [Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN]:
					var goal:Vector2i=u.cell+direction
					if s.walkable(goal,u.movement_type) and s.at_cell(goal).is_empty() and s.command_move(u.instance_id,goal):break
				var order:Dictionary=s.player_ground_orders.orders.get(u.instance_id,{})
				check(order.has("requested_cell") and order.requested_cell==u.destination,"Missing player order MAP%d"%scene)
				if scene==44:check_map44_preview(s)
			s.close()
		print("MAP",scene," v89 / v90 checked")
	check(not graphs.load_scene(2,Vector2i(64,96)) and not graphs.load_scene(5,Vector2i(64,96)),"Unverified graph accepted")
	quit(1 if failures else 0)
