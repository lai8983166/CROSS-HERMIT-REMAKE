extends SceneTree
## Rebuild the native settlement inputs from the sealed 13/5 school lesson.
const Flow:=preload("res://sim/school_postbattle_flow.gd")
const SCHOOL:="res://sim/tests/mandatory_january_37_four_school.json"
const TRACE:="res://sim/tests/mandatory_january_37_four_trace.json"

func _initialize() -> void:
	call_deferred("_run")

func _read(path:String) -> Variant:
	return Flow.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(path)))

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!="6c3187809412a85496b7a74f16da0238480554f8bae45f59c949d722ac6fd4fa":quit(2);return
	if FileAccess.get_sha256(SCHOOL)!="bcb4a98c4da9ae3f4277aaf59cda751b6c11a4523f9ab5a1add47772de1da6c6" or FileAccess.get_sha256(TRACE)!="d6e4154f6246473ba92599fbe979c6ccafc110404cd124c487ab7de79a2d3b25":quit(2);return
	var flow:=Flow.new()
	flow.bundle=_read(args[0]).before
	flow.phase="returned_school"
	var ledger:=Flow.Adventures.initial()
	var rules:=Flow.Adventures.rules()
	for i in 44:
		ledger=Flow.Adventures.advance(ledger,Flow.Adventures._mandatory_id(5+int(i/5),i%5+1))
		Flow.Adventures._open(ledger,5+int((i+1)/5),(i+1)%5+1,rules)
	flow.planning={"ledger":ledger}
	var commands:Array=[{"op":"return_move","kind":"student","member_id":3,"target_group":4,"target_slot":3}]
	commands.append_array(_read(SCHOOL))
	commands.append({"op":"return_select","adventure":37})
	for group in 5:commands.append({"op":"return_mode","group":group,"teaching":false})
	commands.append({"op":"return_depart"})
	for command in commands:
		var result:=flow.execute(command)
		if not result.supported:printerr(command,result);quit(1);return
	var handoff:Dictionary=flow.planning.handoff
	if JSON.stringify(handoff).sha256_text()!="fe9fd769f00777cf8404eb0b76869e55bfd04b5e61bf09207a72c5c813c323c5":printerr("13/5 handoff mismatch");quit(1);return
	var trace:Dictionary=_read(TRACE)
	var proof:=Flow.SortieRecord.replay(handoff,trace)
	if not proof.supported or proof.facts.dungeon_depth!=4 or proof.facts.result_selector!=3:printerr(proof);quit(1);return
	var before:=flow.bundle
	var result:=flow.finish_sortie(trace)
	if not result.supported:printerr(result);quit(1);return
	var packets:={"settlement":{"before":before,"after":flow.bundle},"submission":{"round":handoff.prepared.rounds[0],"ratings":handoff.prepared.class_ratings,"facts":proof.facts}}
	for page in 15:
		if flow.phase=="returned_school":break
		var op:String={"sortie_result":"post_next","post_story":"post_skip","new_week_story":"post_skip","post_workroom":"post_school","school_entry_story":"post_skip"}.get(flow.phase,"")
		if op.is_empty() or not flow.execute({"op":op}).supported:printerr(flow.phase);quit(1);return
	if flow.phase!="returned_school" or [flow.bundle.school.month,flow.bundle.school.week,flow.bundle.school.global_total_511c]!=[14,1,6302227]:quit(1);return
	if DirAccess.make_dir_recursive_absolute(args[1])!=OK:quit(1);return
	for key in packets:
		var file:=FileAccess.open(args[1].path_join(key+".json"),FileAccess.WRITE)
		if file==null:quit(1);return
		file.store_string(JSON.stringify(packets[key]))
		file.close()
	print("13/5 school, four floors, grade 3, returned 14/1, total 6302227")
	quit(0)
