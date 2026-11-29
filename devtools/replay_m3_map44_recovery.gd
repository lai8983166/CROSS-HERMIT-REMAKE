extends SceneTree
const Campaign:=preload("res://sim/school_native_campaign.gd")
func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or FileAccess.get_sha256(args[1])!="5875349e8859da9d650145deeae52855f8e66be4789cfb034d56dea92049af6b":
		quit(2)
		return
	var c:=Campaign.new()
	var s:=Campaign.Sortie.new()
	if not c.load_origin(args[0]) or not s.open(c.departure()):
		quit(2)
		return
	while s._ending_phase=="opening":s.advance_opening(true)
	var rows=JSON.parse_string(FileAccess.get_file_as_string(args[1])).rows
	if FileAccess.get_sha256(args[0])!=JSON.parse_string(FileAccess.get_file_as_string(args[1])).exported_school_sha256:
		quit(2)
		return
	var u:=s.find_unit(28)
	var turret:=s.find_unit(1134)
	for first in [2675,2867]:
		var initial:Array=rows.filter(func(r):return r[0]==first)[0]
		u.cell=Vector2i(initial[1],initial[2])
		u.native_pixel_fp=Vector2i(initial[4],initial[5])
		turret.cell=Vector2i(initial[19],initial[20])
		turret.native_pixel_fp=Vector2i(initial[21],initial[22])
		if not s.command_move(28,Vector2i(68,115)):
			print("reason ",s.reason," plan ",s.map44_movement.plan(s,u,Vector2i(68,115),s._blocked(28))," phase ",s._ending_phase)
			quit(1)
			return
		s.elapsed=first
		var damage:=162 if first==2675 else 108
		s.january_strike_impacts.append([first,1134,28,damage,3])
		s._update_aimed_skills()
		if u.limits.hp!=int(initial[3]):
			quit(1)
			return
		var final_cell:=Vector2i.ZERO
		for age in range(2,93,2):
			s.elapsed=first+age
			s._update_aimed_skills()

			if age<92 and (not u.get("heavy_hit_active",false) or not u.path.is_empty()):
				quit(1)
				return
			if age==32:final_cell=u.native_pixel_fp
		var original:Array=rows.filter(func(r):return r[0]==first+32)[0]
		print(first," position ",final_cell," original ",original.slice(4,6)," restored ",u.destination," path ",u.path.size())
		if final_cell!=Vector2i(original[4],original[5]) or u.get("heavy_hit_active",false) or u.path.is_empty() or u.path.back()!=Vector2i(68,115):
			quit(1)
			return
	quit()
