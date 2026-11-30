extends SceneTree
## Replay MAP31, then read both Chapter309 branches from the pinned original school save.
const Campaign := preload("res://sim/school_native_campaign.gd")
const SOURCE_SHA := "e3769cdba268534ebd3a2f887566f5b9a52d8844bc131d5869d78a8d023ce348"

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=3 or FileAccess.get_sha256(args[0])!=SOURCE_SHA:
		quit(2)
		return
	var trace=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if not trace is Dictionary:
		quit(2)
		return
	for index in range(2):
		if not _run(args[0],Campaign.Sortie.Limits._source_numbers(trace),index,args[2]):
			printerr("Failed Chapter309 choice ",index)
			quit(1)
			return
	quit(0)


func _run(path: String,trace: Dictionary,index: int,directory: String) -> bool:
	var campaign := Campaign.new()
	if not campaign.load_origin(path):return false
	var roster: Array=campaign.state.school.student_ids.duplicate()
	if roster.size()!=34:return false
	var battle := Campaign.Sortie.new()
	if not battle.open(campaign.departure()) or battle.scene_id!=31:return false
	if not Campaign.Record.run_trace(battle,trace).supported or battle.battle_trace()!=trace:return false
	var route := campaign.chapter309(battle)
	if route.is_empty():return false
	var reader := Campaign.Chapter309Reader.new(route)
	var lines := []
	while not reader.complete:
		lines.append_array(reader.pages[reader.cursor].text_indices)
		if reader.question():
			if reader.advance() or not reader.select(index) or reader.select(index):return false
		elif not reader.advance():return false
	var expected := range(47)
	expected.append_array(range(49,93) if index==0 else range(93,142))
	if lines!=expected or reader.advance():return false
	var exit_flags: Dictionary=campaign.state.flags.duplicate()
	if not campaign.finish(battle,directory,reader.choice):return false
	var state:=campaign.state
	if state.school.student_ids!=roster or state.school.week!=2 or state.chapter309_choice!=index:return false
	if state.chapter309_exit_flags!=exit_flags:return false
	print(JSON.stringify({"source":SOURCE_SHA,"choice":index,"answer":route.choice_labels[index],
		"text_indices":lines,"students":state.school.student_ids,"attempted_joins":state.chapter309_existing_members,
		"chapter_exit_flags":exit_flags,"workroom_flags":state.workroom_flags,"school_flags":state.flags,"date":[state.school.month,state.school.week],"score_grade":battle.native_score.grade_index+1}))
	battle.close()
	return true
