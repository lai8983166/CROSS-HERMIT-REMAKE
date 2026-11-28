extends SceneTree
## Replay the complete January expedition and verify every transfer of student state.
const Flow := preload("res://sim/school_postbattle_flow.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")
const HANDOFF_SHA := "75d2aa9fecf5d5a10000889997c8a9c1ef7e3f3413ce0c529b112a41c772046a"
const TRACE_SHA := "5dd2695ba57ba77f41b460125fa3a6afe2ad1df136965e09c24a3e7f78d6cce9"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or FileAccess.file_exists(args[2]):
		quit(2)
		return
	if FileAccess.get_sha256(args[0]) != HANDOFF_SHA or FileAccess.get_sha256(args[1]) != TRACE_SHA:
		printerr("Unexpected school departure or command record")
		quit(1)
		return
	var handoff: Dictionary = Flow.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var trace: Dictionary = Flow.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
	var battle := Sortie.new()
	if not Flow.SortieRecord.valid_trace(trace, [13, 5], 48) or trace.floors.size() != 21 or not battle.open(handoff):
		quit(1)
		return

	var rows: Array = []
	for index in trace.floors.size():
		var floor_trace: Dictionary = trace.floors[index]
		if battle.scene_id != 48 + index or not Flow.SortieRecord.Record.run_trace(battle, floor_trace).supported:
			printerr("Failed floor ", 48 + index)
			quit(1)
			return
		var survivors: Array = []
		for student in battle.controlled_units():
			if student.source_state == 1 and student.limits.hp > 0:
				survivors.append(student.character_id)
		var choice := battle.ending_snapshot()
		if choice.phase != "summary" or battle.battle_trace() != floor_trace:
			printerr("Terminal or command mismatch on floor ", battle.scene_id)
			quit(1)
			return
		var targets_defeated: Array[bool] = []
		var in_exit := battle.dungeon.escaped_id >= 0
		if battle.scene_id < 68:
			for target in battle.january_deep.target_count:
				var boss := battle.find_unit(1249 - target)
				targets_defeated.append(boss.source_state in [2, 3, 4])
			in_exit = battle.controlled_units().any(func(u): return u.side in [0, 1, 2, 3] and battle._on_region(u, "1"))
		rows.append({
			"scene": battle.scene_id, "elapsed": battle.elapsed, "commands": floor_trace.commands.size(),
			"selector": battle._terminal_choice.tactical_result_selector, "script_sub": choice.script_sub,
			"survivors": survivors.size(), "targets_defeated": targets_defeated,
			"in_exit": in_exit, "casualties": battle._own_casualties,
		})
		if index == 20:
			if battle.can_descend() or choice.script_sub != 2 or battle.dungeon.escaped_id < 0 or survivors != [17, 6]:
				printerr("Final escape mismatch")
				quit(1)
				return
			rows[-1].escaped_id = battle.dungeon.escaped_id
			rows[-1].survivor_ids = survivors
			break
		if choice.script_sub not in [2, 5, 8, 11] or not battle.can_descend():
			printerr("No victory transition on floor ", battle.scene_id)
			quit(1)
			return
		var next: Sortie = battle.next_floor()
		if next == null:
			quit(1)
			return
		for previous in battle.controlled_units():
			var current := next.find_unit(previous.instance_id)
			if current.is_empty() or current.source_state != previous.source_state or current.limits != previous.limits:
				printerr("Changed student state in transition ", battle.scene_id, " / ", previous.character_id)
				quit(1)
				return
		battle = next

	var out := FileAccess.open(args[2], FileAccess.WRITE)
	if out == null:
		quit(2)
		return
	out.store_string(JSON.stringify({"handoff_sha256": HANDOFF_SHA, "trace_sha256": TRACE_SHA, "floors": rows}, "  "))
	out.close()
	print("Verified 21 floors and 20 transfers. Last floor ", rows[-1])
	quit(0)
