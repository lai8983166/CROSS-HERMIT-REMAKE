extends SceneTree
## Exercise the player field's pose lookup against the original executable.
const Field := preload("res://ui/player_first_battle_field.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")
const DIRECTIONS := {"N":8,"NE":9,"E":6,"SE":3,"S":2,"SW":1,"W":4,"NW":7}
const TYPES := {3:18,4:14,9:15} # unit archives D1A, C1A, E0A
const BASE := 0x400000
var failures: Array[String] = []


func check(ok: bool, detail: String) -> void:
	if not ok: failures.append(detail)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2: quit(2); return
	var image := FileAccess.get_file_as_bytes(args[1])
	if FileAccess.get_sha256(args[1])!="588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005":
		quit(2); return
	var campaign := Campaign.new()
	var field := Field.new()
	var battle := Sortie.new()
	if not campaign.load_origin(args[0]) or not battle.open(campaign.departure()):
		field.free(); quit(2); return
	field.session = battle
	var checks := 0
	for id: int in TYPES:
		var unit := battle.find_unit(id)
		check(unit.facing=="S","south-facing deployment %d" % id)
		var skin: Dictionary = battle.catalog.skins[unit.skin_key]
		var actions := image.decode_u32(0x60e850-BASE+4*TYPES[id])-BASE
		var programs := image.decode_u32(0x60f070-BASE+4*TYPES[id])-BASE
		for name: String in DIRECTIONS:
			var column := image[0x610510-BASE+DIRECTIONS[name]]
			for action in ["idle","move"]:
				var row := 1 if action=="idle" else 3
				var address := actions+2*(row*8+column)
				var program := image.decode_u16(programs+2*image[address])
				var pose: Dictionary = skin.actions[action][Field.pose_slot(unit,name)]
				check([pose.block,pose.animation,pose.flags]==[program>>8,program&255,image[address+1]&3],
					"%d %s %s" % [id,action,name])
				checks += 1
	while battle._ending_phase=="opening": battle.advance_opening(true)
	var mover := battle.find_unit(3)
	var spring := battle.find_unit(1246)
	var end := Vector2i(31,33)
	var previous: Vector2 = battle.position(mover)
	var diagonal := false
	var moving_frames := 0
	check(battle.command_move(3,end),"move to the south side of the spring")
	for frame in 2400:
		if battle._ending_phase=="event20":battle.advance_event()
		battle.tick()
		var feet: Vector2 = battle.position(mover)
		if feet!=previous:
			moving_frames+=1
			diagonal = diagonal or (feet.x!=previous.x and feet.y!=previous.y)
			check(previous.distance_to(feet)<8.0,"movement discontinuity at %s" % feet)
		check(Vector2i(feet/Vector2(32,16))!=spring.cell,"walked into the spring")
		previous=feet
		if mover.path.is_empty():break
	check(moving_frames>30 and diagonal and mover.cell==end,"spring detour arrival")
	print("Spring crossing: ",moving_frames," moving frames, reached ",mover.cell)
	# The original accepts a click on an occupied destination and replaces
	# the goal near arrival, including on facilities already on our side.
	check(battle.command_move(3,spring.cell),"spring center rejected as an order")
	var clicked: Vector2i=mover.destination
	for frame in 1000:
		if battle._ending_phase=="event20":battle.advance_event()
		battle.tick()
		check(mover.cell!=spring.cell,"stopped inside the spring")
		if mover.path.is_empty():break
	check(clicked==spring.cell and mover.cell==mover.destination and mover.cell!=end
		and mover.cell.distance_squared_to(spring.cell)<=4,"spring arrival should choose a free nearby cell")
	print("Occupied spring goal ",clicked," resolved to ",mover.destination)
	mover.erase("native_pixel_fp")
	# Compare both sides of each facility while the movement interpolator has
	# already committed its destination cell but the feet have not reached it.
	for id in [1244,1245,1246,1247,1248,1249]:
		var object := battle.find_unit(id)
		var center: Vector2i = object.cell
		for step in [Vector2i.DOWN,Vector2i.UP]:
			mover.from_cell = center-step+Vector2i.RIGHT
			mover.cell = center+Vector2i.RIGHT
			mover.movement_frames=8
			mover.move_started_frame=battle.frame
			check(field._drawn_before(mover,object)==(step==Vector2i.DOWN),"depth on approach %s" % id)
			mover.from_cell=center+Vector2i.RIGHT
			mover.cell=center+step+Vector2i.RIGHT
			mover.move_started_frame=battle.frame-4
			check(field._drawn_before(mover,object)==(step==Vector2i.UP),"depth on exit %s" % id)
	# Old saved transcripts retain the path rules that produced them.
	campaign.save_version=88
	var legacy := Sortie.new()
	check(legacy.open(campaign.departure()) and not legacy.player_ground_orders,"legacy v88 admission")
	group_arrival(args[0])
	field.free()
	for detail in failures: printerr(detail)
	print("MAP01: %d native pose lookups and 24 facility depth checks, %d failures" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)


func group_arrival(path: String) -> void:
	var fresh := Campaign.new()
	var session := Sortie.new()
	if not fresh.load_origin(path) or not session.open(fresh.departure()):
		check(false,"group departure")
		return
	while session._ending_phase=="opening": session.advance_opening(true)
	var group := session.controlled_units()
	var destinations := [Vector2i(31,22),Vector2i(32,19),Vector2i(31,23)]
	var native_endpoints := [
		[Vector2i(33,22),Vector2i(31,22),Vector2i(31,24)],
		[Vector2i(32,21),Vector2i(32,19),Vector2i(33,20)],
		[Vector2i(31,23),Vector2i(31,25),Vector2i(33,23)]]
	for index in destinations.size():
		var goal: Vector2i=destinations[index]
		for member in group:
			check(session.command_move(member.instance_id,goal) and member.destination==goal,"shared goal")
		for frame in 1800:
			if session._ending_phase=="event20":session.advance_event()
			session.tick()
			if group.all(func(u): return u.path.is_empty()):break
		var endpoints := group.map(func(u): return u.cell)
		print("Shared goal ",goal,"; settled cells ",endpoints)
		if index<2:
			check(endpoints==native_endpoints[index],"three native landing cells for goal %s" % goal)
		else:
			# The original's whole-field allocator also advances between student
			# searches. Check free distinct arrivals without assuming that clock.
			var occupied := {}
			for member in group:
				var cell: Vector2i = member.cell
				check(member.path.is_empty() and member.destination==cell
					and session.walkable(cell,member.movement_type) and cell.distance_squared_to(goal)<=4
					and not occupied.has(cell),"invalid group landing cell %s" % cell)
				occupied[cell]=true
			check(occupied.has(goal),"first arrival must occupy the requested cell")
			# Independently replay the two recorded 43D660 searches with their
			# native starting counter. The first student is already at the goal.
			session._placement_rotation=3
			var native_occupied := {goal:true}
			for who in [2,1]:
				var slot := session._select_free_cell(goal,31,group[who].movement_type,native_occupied)
				check(slot==native_endpoints[index][who],"recorded allocator search for %d" % group[who].instance_id)
				native_occupied[slot]=true
