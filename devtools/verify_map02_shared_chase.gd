extends "verify_map02_patrol.gd"
## timedLater, actual march request at 123. Replay both save rules.
const RANDOM := {2042:[458378840,1975],2044:[2201178682,1977],2074:[3641749881,2008]}

func exercise(c: Campaign) -> void:
	var s:=open_battle(c)
	if not s:check(false,"Open MAP02");return
	var patrol=s.two_mission.patrol
	while s.elapsed<2074 and s._ending_phase=="active":
		if s.elapsed==122:
			for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"March")
		s.tick()
		var t:=s.elapsed
		var u:=s.find_unit(1226)
		if c.save_version==109:
			if t==2044:check(u.target<0 and patrol.rolls.count==1976,"Keep prior patrol")
			continue
		if RANDOM.has(t):
			check([patrol.rolls.state,patrol.rolls.count]==RANDOM[t],"Draws at %d"%t)
			check(u.target==4 and u.cell==Vector2i(30,59),"Retain archer during wait")
		if t==2042:check(patrol.waiting.get(1226)==2041 and u.visual=="idle","Wait after losing sight")
		if t==2074:check(not patrol.waiting.has(1226),"Wait ended")
	check(s.elapsed==2074,"Reached end of wait")
	replay(s,c)
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!=SOURCE or not c.load_origin(args[0]):
		printerr("Pass returned.sav")
		quit(2)
		return
	for version in [109,110]:
		c.save_version=version
		exercise(c)
	print("MAP02 shared pursuit and replay: ",failures," failures")
	quit(1 if failures else 0)
