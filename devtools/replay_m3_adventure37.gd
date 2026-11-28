extends SceneTree
## Replay adventure 37 from the 13/5 campaign school through the next school entry.
const Model := preload("res://sim/school_playground.gd")
const Record := preload("res://sim/school_sortie_record.gd")
const TRACE := "res://sim/tests/mandatory_january_37_trace.json"
const JOBS := [[9,27],[5,8],[8,28],[6,8],[1,8],[16,7],[17,7],[14,7],[15,8],[11,7],[18,8],[32,7],[2,8],[28,7],[20,7],[21,8],[4,8]]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1,5] or FileAccess.get_sha256(args[0])!="1f568e05f6615d7f83a826cc90bf44e8b4f00f39cb9056df690e8eedaa9c164c" or FileAccess.get_sha256(TRACE)!="e22a86acb6f25cdfc3c7b36bb10a43f703c3aa612fa51245b3bc196946f3eadf":quit(2);return
	var depth:=3 if args.size()==1 else int(args[3])
	var grade:=4 if args.size()==1 else int(args[4])
	var trace_path:=TRACE if args.size()==1 else args[2]
	if depth not in [1,2,3,4] or grade not in [1,2,3,4,5] or not FileAccess.file_exists(trace_path):quit(2);return
	var school:=Model.new()
	if not school.load_week_state(args[0]).supported or school.stage()!="returned_school":quit(1);return
	var entry: Dictionary=school.read_postbattle().bundle.school
	if [entry.month,entry.week,entry.adventure_gate]!=[13,5,0]:quit(1);return
	var commands: Array=[{"op":"return_move","kind":"student","member_id":3,"target_group":4,"target_slot":3}]
	if args.size()==1:
		for row in JOBS:commands.append({"op":"return_job","member":row[0],"job":row[1]})
	else:
		var preparatory=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
		if not preparatory is Array:quit(2);return
		for command in preparatory:
			if not command is Dictionary or command.get("op") not in ["return_move","return_job","return_skill","return_gear"]:quit(2);return
			commands.append(command)
	commands.append({"op":"return_select","adventure":37})
	for i in 5:commands.append({"op":"return_mode","group":i,"teaching":false})
	commands.append({"op":"return_depart"})
	for command in commands:
		var result:=school.execute(command)
		if not result.supported:printerr(command,result);quit(1);return
	var handoff: Dictionary=school.read_postbattle().planning.handoff
	var trace=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(trace_path)))
	var proof:=Record.replay(handoff,trace)
	if not proof.supported or proof.facts.get("dungeon_depth")!=depth or proof.facts.get("result_selector")!=grade:printerr(proof);quit(1);return
	if not school.execute({"op":"sortie_finish","trace":trace}).supported:quit(1);return
	for page in 15:
		var phase:=school.stage()
		if phase=="returned_school":break
		var op: String={"sortie_result":"post_next","post_story":"post_skip","new_week_story":"post_skip","post_workroom":"post_school","school_entry_story":"post_skip"}.get(phase,"")
		if op.is_empty() or not school.execute({"op":op}).supported:printerr(phase);quit(1);return
	var after: Dictionary=school.read_postbattle().bundle.school
	if school.stage()!="returned_school" or [after.month,after.week]!=[14,1]:quit(1);return
	print("Adventure 37 authenticated, %d floors, result %d, returned to school 14/1"%[depth,grade])
	quit(0)
