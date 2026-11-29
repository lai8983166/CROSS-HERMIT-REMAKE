extends SceneTree
const Campaign:=preload("res://sim/school_native_campaign.gd")
const Movement:=preload("res://sim/school_map44_move.gd")
func _initialize():
	var args:=OS.get_cmdline_user_args()
	var campaign:=Campaign.new()
	var s:=Campaign.Sortie.new()
	if args.size()!=2 or FileAccess.get_sha256(args[1])!="060ea19292d0bea43edbb4ae09f4ab3e0e566e56844d0ca0cc94c5733320b276" or FileAccess.get_sha256(args[0])!="215a6de8c40c73b1fe06d8c05b10a65ffc2f276d92c47554771b2c4e942602ec" or not campaign.load_origin(args[0]) or not s.open(campaign.departure()):
		quit(2)
		return
	var cases=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	for row in cases:
		var u:=s.find_unit(1000+int(row[1]))
		var start:=Vector2i(row[2][0],row[2][1])
		var goal:=Movement.patrol_goal(s,u,Vector2i(row[3][0],row[3][1]))
		if u.cell!=start or goal!=Vector2i(row[4][0],row[4][1]):
			print("mismatch ",row," start ",u.cell," goal ",goal)
			quit(1)
			return
	while s._ending_phase=="opening":s.advance_opening(true)
	for row in cases:
		while s.elapsed<int(row[0]):s.tick()
		var u:=s.find_unit(1000+int(row[1]))
		if u.destination!=Vector2i(row[4][0],row[4][1]) or not s.map44_movement.orders.has(u.instance_id):
			quit(1)
			return
	print("matched ",cases.size()," original patrol goals and autonomous opening orders")
	quit(0 if cases.size()==13 else 1)
