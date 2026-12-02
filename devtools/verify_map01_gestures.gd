extends SceneTree
## Observe the normal player scene while a qualified guest mouse driver operates its window.
var entry
var receipt: FileAccess
var last := -1
var out := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	out = OS.get_environment("MAP01_PROOF")
	if not out.is_absolute_path() or DisplayServer.get_name() != "Windows":
		quit(2)
		return
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(2)
		return
	await scene_changed
	entry = current_scene
	receipt = FileAccess.open(out.path_join("frames.jsonl"),FileAccess.WRITE)

func _process(_delta: float) -> bool:
	if not receipt or Time.get_ticks_msec() - last < 85: return false
	last = Time.get_ticks_msec()
	var view = entry.current
	if not view: return false
	var row := {"ms":last,"pid":OS.get_process_id(),"hwnd":DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE),"screen":entry.screen,"focus":root.has_focus(),
		"window":[DisplayServer.window_get_position().x,DisplayServer.window_get_position().y,
		DisplayServer.window_get_size().x,DisplayServer.window_get_size().y]}
	if entry.screen == "title": row.merge({"ready":view.allows_idle(),"pointer":[view._pointer.x,view._pointer.y],"hover":view._selected})
	if entry.screen == "load": row.entries = view._entries.size()
	if entry.screen == "school": row.date = entry.school_fields.date
	if entry.screen == "sortie":
		var session = view.session
		row.merge({"stage":view.stage,"clock":session.elapsed,"selected":view.selected_members,
			"camera":[view.camera.x,view.camera.y],"drag":view.selecting,"trace":session._trace.slice(-3)})
		var units := []
		for id in [3,4,9]:
			var unit: Dictionary = session.find_unit(id)
			if unit.is_empty(): continue
			var pixel: Vector2 = session.position(unit)
			units.append([id,unit.cell.x,unit.cell.y,pixel.x,pixel.y,unit.facing,unit.destination.x,unit.destination.y])
		row.units=units
		row.detail=view._inspected_member().get("character_id",-1)
	receipt.store_line(JSON.stringify(row))
	receipt.flush()
	return false
