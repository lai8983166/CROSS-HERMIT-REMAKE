extends SceneTree
## Read the same zero-order timeline in a versioned school battle.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 or FileAccess.get_sha256(args[0])!=args[1]:quit(2);return
	var campaign:=Campaign.new()
	if not campaign.load_origin(args[0]):quit(2);return
	campaign.save_version=int(args[2])
	var s:=Sortie.new()
	if not s.open(campaign.departure()) or s.scene_id!=2:quit(2);return
	while s._ending_phase=="opening":s.advance_opening(true)
	var initial_commands: Array = s.battle_trace().commands.duplicate(true)
	for clock in [2,30,60,120,300,600,1000,1550,1600]:
		while s.elapsed<clock and s._ending_phase=="active":s.tick()
		var actors := []
		for u in s.units:
			if u.source_state!=0:
				actors.append([u.instance_id,u.character_id,u.source_state,u.cell.x,u.cell.y,u.target,u.limits.hp])
		print(JSON.stringify({"clock":s.elapsed,"actors":actors,"phase":s._ending_phase}))
		if s._ending_phase!="active":break
	if s.battle_trace().commands!=initial_commands:
		printerr("Unexpected player orders")
		quit(1)
		return
	s.close()
	quit(0)
