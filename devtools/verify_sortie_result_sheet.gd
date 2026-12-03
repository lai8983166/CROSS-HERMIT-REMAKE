extends SceneTree
## Replay the archived MAP02 campaign and record the actual result-sheet renderer for the x86 comparison.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Sheet := preload("res://ui/sortie_result_sheet.gd")

class Surface:
	var session
	var results := [0, 1, 2]
	var result_slots: PackedInt32Array
	var result_loot: Array
	var sprites := []
	func draw_piece(sheet: int, point: Vector2, source: Rect2) -> void:
		sprites.append([sheet, int(point.x), int(point.y), int(source.position.x), int(source.position.y), int(source.size.x), int(source.size.y)])
	func draw_rect(rect: Rect2, color: Color) -> void:
		sprites.append(["rect", int(rect.position.x), int(rect.position.y), int(rect.size.x), int(rect.size.y), color.to_html()])

func _initialize() -> void:
	call_deferred("run")

func fail(message: String) -> void:
	printerr(message)
	quit(1)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		fail("Pass the school-week2.SAV, the archived campaign resume ZIP, and a JSON output path.")
		return
	var archive := ZIPReader.new()
	if archive.open(args[1]) != OK:
		fail("Cannot open resume proof")
		return
	var receipt = JSON.parse_string(archive.read_file("school-week3.chschool").get_string_from_utf8())
	var reference = JSON.parse_string(archive.read_file("resume.json").get_string_from_utf8())
	archive.close()
	if not receipt is Dictionary or not reference is Dictionary or receipt.source_sha256 != FileAccess.get_sha256(args[0]):
		fail("Week-two source differs from the archived return")
		return
	var entry = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(entry)
	await process_frame
	entry._load_slot(args[0])
	if entry.screen != "school":
		fail("Source did not open in the school")
		return
	entry.campaign.save_version = int(receipt.version)
	entry._depart()
	if entry.screen != "sortie":
		fail("School departure failed")
		return
	var battle = entry.current
	battle.set_process(false)
	var s = battle.session
	if s.scene_id != 2 or battle.results.size() != 3 or battle.result_slots.size() != 20:
		fail("Missing native MAP02 result assets or original seats")
		return
	var trace: Dictionary = Campaign.Sortie.Limits._source_numbers(receipt.rounds[0].trace)
	if not Campaign.Record.run_trace(s,trace).supported or s.battle_trace() != trace or s._ending_phase != "summary":
		fail("Archived MAP02 commands failed to reach their result")
		return
	var score: Dictionary = s.native_score
	if not score.get("supported",false) or [score.task_grade,score.total_delta,score.total_after] != [int(reference.result.task_grade),int(reference.result.total_delta),int(reference.result.total_after)]:
		fail("Terminal grade/award/total %s differ from archived %s" % [[score.get("task_grade"),score.get("total_delta"),score.get("total_after")], reference.result])
		return
	battle.stage = "verdict"
	battle._confirm()
	if battle.stage != "results" or battle.result_loot.size() != 7 or battle.result_loot != entry.campaign.loot_groups(s):
		fail("School result did not receive its own drops")
		return
	var output := FileAccess.open(args[2],FileAccess.WRITE)
	if not output:
		fail("Cannot write result observations")
		return
	var surface := Surface.new()
	surface.session = s
	surface.result_loot = battle.result_loot
	surface.result_slots = battle.result_slots.duplicate()
	var cases := []
	for case in 2:
		if case == 1:
			# Original seat coordinates can include gaps within or between classes.
			var original := surface.result_slots.duplicate()
			for i in 20:
				surface.result_slots[(i * 7 + 2) % 20] = original[i]
		surface.sprites = []
		Sheet.draw(surface)
		cases.append({"slots":Array(surface.result_slots), "sprites":surface.sprites})
	var facts: Dictionary = s.result_inputs()
	output.store_string(JSON.stringify({"score":score,"old":s.departure.initial_total,"members":facts.units,"items":surface.result_loot,"cases":cases}))
	output.close()
	print("MAP02 grade %d, cumulative %d, award %d, prior %d, %d reward groups, %d frames, %d drawing commands per observation" % [score.task_grade, score.total_after, score.total_delta, s.departure.initial_total, surface.result_loot.size(), trace.ticks, surface.sprites.size()])
	s.close()
	entry.free()
	quit(0)
