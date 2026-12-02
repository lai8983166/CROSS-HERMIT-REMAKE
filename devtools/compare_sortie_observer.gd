extends "res://verify_map01_gestures.gd"
## The inherited observer starts the configured main scene and opens frames.jsonl.
## Only the external guest mouse driver supplies input.

func _process(_delta: float) -> bool:
	if not receipt or Time.get_ticks_msec() - last < 60: return false
	last = Time.get_ticks_msec()
	var view = entry.current
	if not view: return false
	var row := {"ms":last, "screen":entry.screen, "pid":OS.get_process_id(),
		"hwnd":DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)}
	match entry.screen:
		"title": row.ready = view.allows_idle()
		"load": row.entries = view._entries.size()
		"school": row.date = entry.school_fields.date
		"sortie":
			var s = view.session
			row.merge({"stage":view.stage, "clock":s.elapsed, "frame":s.frame,
				"selected":view.selected_members, "camera":[view.camera.x,view.camera.y],
				"drag":view.selecting, "detail":view._inspected_member().get("character_id",-1),
				"trace_count":s._trace.size(), "trace":s._trace.slice(-3), "party":{}, "patrol":[]})
			for id in [3,4,9]:
				var unit: Dictionary = s.find_unit(id)
				if unit.is_empty(): continue
				var foot: Vector2 = s.position(unit)
				var body: Rect2 = view.field.hit_rect(unit)
				row.party[str(id)] = {"cell":[unit.cell.x,unit.cell.y], "foot":[foot.x,foot.y],
					"destination":[unit.destination.x,unit.destination.y], "target":unit.target,
					"steps":unit.path.size(), "visual":unit.visual, "facing":unit.facing,
					"hp":unit.limits.hp, "mp":unit.limits.mp, "strategy":unit.get("ai_strategy",2),
					"hit_center":[body.get_center().x,body.get_center().y+view.BATTLEFIELD.position.y]}
			for enemy in s.units:
				if enemy.side != 5 or enemy.category != 5 or enemy.source_state != 1: continue
				row.patrol.append([enemy.instance_id,enemy.cell.x,enemy.cell.y,enemy.target,enemy.path.size()])
	receipt.store_line(JSON.stringify(row))
	receipt.flush()
	return false
