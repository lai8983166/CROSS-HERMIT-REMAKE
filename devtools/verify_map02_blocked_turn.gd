extends "verify_map02_patrol.gd"
## nativeMarch and marchLater both observe the request at 123 with strategy 2.
const FEET := {
	1468:Vector2i(122407804,52696319),1470:Vector2i(122407804,52696319),
	1472:Vector2i(122388356,52697759),1488:Vector2i(122077834,52722858)}
const RANDOM := {1468:[1767663410,1841],1470:[166270195,1842],1588:[4140448157,1852],
	1634:[3407995970,1857],1676:[2570155752,1863],1700:[2106679469,1868],1792:[2037288374,1909]}

func exercise(c: Campaign) -> void:
	var s:=open_battle(c)
	if not s:check(false,"Open MAP02");return
	while s.elapsed<1792 and s._ending_phase=="active":
		if s.elapsed==122:
			for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"March")
		s.tick()
		var t:=s.elapsed
		var u:=s.find_unit(1206)
		var rolls=s.two_mission.patrol.rolls
		if c.save_version==108:
			if t==1470:check(rolls.count==1841,"Keep prior replay")
			continue
		if FEET.has(t):check(u.native_pixel_fp==FEET[t],"Foot at %d was %s"%[t,u.native_pixel_fp])
		if t==1470:check(u.destination==Vector2i(54,50),"New patrol ray")
		if RANDOM.has(t):check([rolls.state,rolls.count]==RANDOM[t],"Shared draws at %d were %d/%d"%[t,rolls.state,rolls.count])
		if t==1700:check(s.find_unit(9).limits.hp==40,"No extra hit")
		if t==1792:check(s.find_unit(4).limits.hp==29,"Sentry damage after the blocked turn")
	check(s.elapsed==1792,"Reached the next exchange")
	replay(s,c)
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!=SOURCE or not c.load_origin(args[0]):
		printerr("Pass returned.sav")
		quit(2)
		return
	for version in [108,109]:
		c.save_version=version
		exercise(c)
	print("MAP02 blocked patrol and replay: ",failures," failures")
	quit(1 if failures else 0)
