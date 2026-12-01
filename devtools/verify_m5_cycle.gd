extends SceneTree
const School := preload("res://school_playground.tscn")
const Session := preload("res://sim/school_cycle_session.gd")
const Native := preload("res://sim/school_native_campaign.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 5 or not verify(args):
		printerr("Cycle comparison failed")
		quit(1)
		return
	quit(0)

func verify(args: PackedStringArray) -> bool:
	var raw := FileAccess.get_file_as_bytes(args[0])
	var year_zero := Session.Inherit.transform(raw)
	Session.Inherit.seal(year_zero)
	if year_zero != FileAccess.get_file_as_bytes(args[1]):return false
	var cap := raw.duplicate()
	cap.encode_s16(0x1a4,99)
	Session.Inherit.seal(cap)
	var capped := Session.Inherit.transform(cap)
	Session.Inherit.seal(capped)
	if capped != FileAccess.get_file_as_bytes(args[4]):return false
	var invalid := raw.duplicate()
	invalid[0x128] ^= 1
	var cycle := Session.new()
	if cycle.load_school(invalid):return false
	var prior_week := raw.duplicate()
	prior_week.encode_s16(0x1a8,4)
	Session.Inherit.seal(prior_week)
	if cycle.load_school(prior_week) or cycle.confirm_year():return false

	var school := School.instantiate()
	school.auto_load = false
	school.autosave = false
	root.add_child(school)
	school.find_child("open_cycle",true,false).pressed.emit()
	var dialog = school.get_node("CycleDialog")
	dialog.choose.file_selected.emit(args[0])
	if not dialog.visible or dialog.cycle.phase != "final_school":return false
	dialog.actions.get_child(0).pressed.emit()
	var chain := []
	var pages := 0
	for step in 1000:
		match dialog.cycle.phase:
			"opening","entry":
				pages += 1
			"workroom":
				chain.append_array(dialog.cycle.player.chain)
			"school":
				break
			_:
				return false
		dialog.actions.get_child(0).pressed.emit()
	chain.append_array(dialog.cycle.player.chain)
	if chain != ["003","004","005","006"] or pages == 0:return false
	dialog.actions.get_child(0).pressed.emit()
	if not dialog.output.visible:return false
	dialog.output.file_selected.emit(args[3])
	if FileAccess.get_file_as_bytes(args[3]) != FileAccess.get_file_as_bytes(args[2]):return false
	if not cycle.load_school(FileAccess.get_file_as_bytes(args[3])) or cycle.phase != "school":return false
	if cycle.confirm_year() or cycle.save_school(args[3]):return false
	var next := Native.new()
	if not next.load_origin(args[3]) or next.departure().is_empty():return false
	print(JSON.stringify({"chain":chain,"pages":pages,"new_save_sha256":FileAccess.get_sha256(args[3])}))
	return true
