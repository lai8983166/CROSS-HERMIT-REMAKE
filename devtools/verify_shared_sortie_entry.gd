extends SceneTree
## Each argument pair is a real school save and its expected adventure.
const CommonBattle := preload("res://ui/player_sortie_battle.gd")
const FirstBattle := preload("res://ui/player_first_battle.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 0 or args.size() % 2 != 0:
		quit(2)
		return
	var entry = load("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	for index in range(0,args.size(),2):
		var scene := int(args[index+1])
		entry._load_slot(args[index])
		if entry.screen != "school":
			printerr("Cannot load school save ",args[index])
			quit(1)
			return
		var handoff: Dictionary = entry.campaign.departure()
		entry._depart()
		var view = entry.current
		if entry.screen != "sortie" or not view is CommonBattle or (view is FirstBattle) != (scene == 1):
			printerr("Incorrect battle view for adventure ",scene)
			quit(1)
			return
		var battle = view.session
		var members := []
		for unit in battle.controlled_units():
			members.append(unit.character_id)
		for player in handoff.participants:
			if player.character_id not in members:
				printerr("Missing deployed character ",player.character_id)
				quit(1)
				return
		var pixels := Vector2(battle.field_width*32,battle.field_height*16)
		if battle.scene_id != scene or view.field.texture.get_size() != pixels or view.notice == null:
			printerr("Incorrect mission resources for ",scene)
			quit(1)
			return
		view._set_camera(pixels)
		if view.camera != (pixels-Vector2(1024,568)).max(Vector2.ZERO):
			printerr("Incorrect camera limit ",view.camera)
			quit(1)
			return
		var steps := 0
		while view.stage in ["opening","notice"] and steps < 256:
			view._confirm()
			steps += 1
		if view.stage != "active":
			printerr("Mission opening did not yield control: ",view.stage)
			quit(1)
			return
		print("MAP",scene," ",pixels," team ",members," opening steps ",steps)
		view._leave()
		if entry.screen != "school":
			printerr("Battle close did not restore school")
			quit(1)
			return
		await process_frame
	quit(0)
