extends SceneTree
## Run against an isolated Godot user profile. The school validates the recorded battle again at return.
const Roles := preload("res://sim/all_result_role_replay.gd")
const Record := preload("res://sim/school_battle_record.gd")
const CommonBattle := preload("res://ui/player_sortie_battle.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var school = load("res://school_playground.tscn").instantiate()
	school.auto_load = false
	school.autosave = false
	school.save_path = "user://map05-common-battle-test.json"
	root.add_child(school)
	var fixture: Dictionary = Roles._integers(JSON.parse_string(FileAccess.get_file_as_string("res://data/school_playground_legacy_v3.json")))
	var restored: Dictionary = school.model.restore(fixture.cases[1].save)
	if not restored.supported:
		printerr("Legacy school restore failed ",restored)
		quit(1)
		return
	for op in ["workroom_open","work_start","work_skip","school_enter"]:
		var step: Dictionary = school.model.execute({"op":op})
		if not step.supported:
			printerr("Legacy school step ",op," failed ",step)
			quit(1)
			return
	school.page = "adventure"
	school.refresh()
	if school.adventure_start_button.disabled:
		printerr("Ready fifth-week school blocked departure")
		quit(1)
		return
	school.adventure_start_button.pressed.emit()
	var view = school.sortie_trial
	if not view is CommonBattle or not view.visible or school.panel.visible:
		printerr("MAP05 did not enter the shared battle view")
		quit(1)
		return
	var battle = view.session
	var record: Dictionary = Roles._integers(JSON.parse_string(FileAccess.get_file_as_string("res://data/school_postbattle_battle_record.json")))
	var replay := Record.run_trace(battle,record.trace)
	if not replay.supported or battle.ending_snapshot().outcome != record.expected_outcome:
		printerr("MAP05 command replay diverged ",replay)
		quit(1)
		return
	view._sync()
	for i in 12:
		if not is_instance_valid(school.sortie_trial): break
		view._confirm()
	var receipt: Dictionary = school.last_battle_handoff
	if is_instance_valid(school.sortie_trial) or receipt.get("successor") != "adv_ch003_pending" or receipt.get("battle_trace") != record.trace or school.model.read_postbattle().is_empty():
		printerr("MAP05 battle result failed to return to school ",school.model.stage())
		quit(1)
		return
	print("MAP05 full battle receipt accepted: ",record.trace.ticks," ticks, ",record.trace.commands.size()," commands, ",receipt.outcome,", school ",school.model.stage())
	quit(0)
