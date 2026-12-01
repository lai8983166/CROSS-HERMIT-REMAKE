extends SceneTree
## Replay a completed command save, then use the school's normal next-cycle controls.
const School := preload("res://school_playground.tscn")
const Native := preload("res://sim/school_native_campaign.gd")
const Cycle := preload("res://sim/school_cycle_session.gd")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or FileAccess.file_exists(args[1]):
		printerr("Expected a completed remake year and a fresh output path")
		quit(1)
		return
	var school := School.instantiate()
	school.auto_load = false
	school.autosave = false
	root.add_child(school)
	var restored: Dictionary = school.model.restore_text(FileAccess.get_file_as_string(args[0]))
	if not restored.supported:
		printerr(restored)
		quit(1)
		return
	school.refresh()
	var action := school.postbattle_panel.find_child("inherit_completed_year",true,false) as Button
	if action == null or not action.is_visible_in_tree():
		printerr("Completed school did not offer inheritance")
		quit(1)
		return
	action.pressed.emit()
	var ui = school.get_node("CycleDialog")
	if not ui.visible or ui.cycle.phase != "final_school":
		quit(1)
		return
	var last_year: Dictionary = school.model.read_postbattle().bundle
	var verified_roles := 0
	for r in last_year.participants:
		var pos: int = Cycle.Inherit.ROLES+r.character_id*0x4a0
		for i in 7:
			if ui.cycle.raw[pos+12+i*8] != r.attributes[i] or ui.cycle.raw.decode_s32(pos+16+i*8) != r.growth_pools[i]:
				printerr("Final-year character projection differs: ",r.character_id)
				quit(1)
				return
		verified_roles += 1
	for id in last_year.get("personal_spending",{}):
		if ui.cycle.raw.decode_s32(Cycle.Inherit.PACKAGES+int(id)*0x124+0x11c) != last_year.personal_spending[id]:
			quit(1)
			return
	ui.actions.get_child(0).pressed.emit()
	for step in 1000:
		if ui.cycle.phase == "school":
			break
		if ui.cycle.phase not in ["opening","workroom","entry"]:
			quit(1)
			return
		ui.actions.get_child(0).pressed.emit()
	var native := Native.new()
	if ui.cycle.phase != "school" or not ui.cycle.save_school(args[1]) or not native.load_origin(args[1]):
		quit(1)
		return
	var handoff := native.departure()
	var members: Array = handoff.get("participants",[])
	if members.size() != 3 or ui.cycle.raw.decode_s16(0x1a4) != mini(last_year.school.difficulty+1,99):
		quit(1)
		return
	for member in members:
		var r: Dictionary = last_year.participants.filter(func(p):return p.character_id == member.character_id)[0]
		for i in 7:
			if member.attributes[i] != (r.attributes[i] >> 1):
				printerr("Inherited sortie attribute differs: ",member.character_id)
				quit(1)
				return
	print(JSON.stringify({"verified_roles":verified_roles,"new_cycle":ui.cycle.raw.decode_s16(0x1a4),
		"playable_map":handoff.scene.scene_id,"save_sha256":FileAccess.get_sha256(args[1])}))
	quit(0)
