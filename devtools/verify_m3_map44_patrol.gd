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
	if s._map44_party_sees(Vector2i(68,117)) or not s._map44_party_sees(Vector2i(63,60)) or not s._map44_party_sees(Vector2i(73,99)):
		push_error("original opening sight mismatch")
		quit(1)
		return
	for row in cases:
		var u:=s.find_unit(1000+int(row[1]))
		var start:=Vector2i(row[2][0],row[2][1])
		var goal:=Movement.patrol_goal(s,u,Vector2i(row[3][0],row[3][1]))
		if u.cell!=start or goal!=Vector2i(row[4][0],row[4][1]):
			print("mismatch ",row," start ",u.cell," goal ",goal)
			quit(1)
			return
	while s._ending_phase=="opening":s.advance_opening(true)
	if s.command_attack(28,1134):
		push_error("hidden target accepted as a direct attack")
		quit(1)
		return
	for row in cases:
		while s.elapsed<int(row[0]):s.tick()
		var u:=s.find_unit(1000+int(row[1]))
		if u.destination!=Vector2i(row[4][0],row[4][1]) or not s.map44_movement.orders.has(u.instance_id):
			quit(1)
			return
	print("matched ",cases.size()," original patrol goals and autonomous opening orders")
	var spawned:={1146:Vector2i(30,120),1147:Vector2i(28,120),1148:Vector2i(29,121),
		1149:Vector2i(11,109),1150:Vector2i(12,108),1151:Vector2i(13,107)}
	while s.elapsed<846:s.tick()
	var patrol:=s.find_unit(1132)
	if patrol.destination!=Vector2i(34,91):
		push_error("slot 132 did not turn east after the northeast segment")
		quit(1)
		return
	while s.elapsed<1470:s.tick()
	for id in spawned:
		var before:=s.find_unit(id)
		if not before.is_empty() and before.source_state==1:
			push_error("early summon %s" % id)
			quit(1)
			return
	s.tick()
	for id in spawned:
		var after:=s.find_unit(id)
		if after.is_empty() or after.source_state!=1 or after.cell!=spawned[id]:
			push_error("summon mismatch %s at clock %s" % [id,s.elapsed])
			quit(1)
			return
	print("matched six original summon cells at clock ",s.elapsed)
	quit(0 if cases.size()==13 else 1)
