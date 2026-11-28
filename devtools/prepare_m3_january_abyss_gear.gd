extends SceneTree
## Rebuild the original school equipment and combat samples for the January dungeon inventory.
const Adventures := preload("res://sim/school_return_adventures.gd")
const Courses := preload("res://sim/school_return_courses.gd")
const Jobs := preload("res://sim/school_job_eligibility.gd")
const Skills := preload("res://sim/school_personal_skills.gd")

func _init() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [2,3] or DirAccess.dir_exists_absolute(args[1]):quit(2);return
	var source:Dictionary=Adventures.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var school:Dictionary=source.before
	if school.school.month!=13 or school.school.week!=5:quit(2);return
	for move in [[3,4,3],[15,-1,-1],[10,4,2],[18,-1,-1],[26,4,1]]:
		var moved:=Adventures.Return.move_member(school,{"kind":"student","member_id":move[0],"target_group":move[1],"target_slot":move[2]})
		if not moved.supported:printerr(moved);quit(1);return
		school=moved.after
	for pair in [[2,8],[9,17],[4,16],[32,1],[1,8],[14,7],[11,7],[28,7]]:
		var changed:=Jobs.change_job(school,pair[0],pair[1])
		if not changed.supported:printerr(changed);quit(1);return
		school=changed.after
	var ledger:=Adventures.initial()
	var rules:=Adventures.rules()
	for k in 44:
		ledger=Adventures.advance(ledger,Adventures._mandatory_id(5+int(k/5),k%5+1))
		Adventures._open(ledger,5+int((k+1)/5),(k+1)%5+1,rules)
	for pair in [[9,31],[6,2],[16,33],[20,2],[21,33],[4,20],[10,2]]:
		var skill:=Skills.equip(school,pair[0],pair[1],0)
		if not skill.supported:printerr(skill);quit(1);return
		school=skill.after
	var gear:=preload("res://sim/school_january_gear.gd")
	var outputs:Dictionary={"before":school}
	var commands:Array=[]
	var loadout:Array=[
		[20,22,0],[20,84,1],[20,9,2],[20,108,3],[6,95,0],
		[16,104,0],[17,188,0],[5,111,0],[6,80,1],[20,56,4],
		[16,61,1],[16,55,2],[16,48,3],[21,44,0],[17,43,1],
		[16,47,4],[16,33,5],[16,23,6],[6,19,2],[5,14,1],
		[5,8,2],[20,7,5],[3,66,0],[17,70,2]
	]
	if args.size()==3:
		if args[2]=="--reserve":loadout=[[5,3,0]]
		elif args[2]=="--weapons":loadout.append_array([[17,85,3],[6,49,3],[20,109,6],[4,65,0],[3,30,1]])
		else:quit(2);return
	for row in loadout:
		var changed:=gear.equip(school,row[0],row[1],row[2])
		if not changed.supported:printerr(row,changed);quit(1);return
		school=changed.after
		commands.append({"op":"return_gear","member_id":row[0],"item":row[1],"slot":row[2]})
	var selected:=Adventures.select(school,ledger,48)
	if not selected.supported:printerr(selected);quit(1);return
	school=selected.after
	for group in 5:
		var mode:=Courses.set_mode(school,group,false)
		if mode.supported:school=mode.after
	var plan:=Adventures.submit(school,ledger)
	if not plan.supported:printerr(plan);quit(1);return
	outputs.merge({"after":school,"commands":commands,"handoff":plan.handoff})
	if DirAccess.make_dir_recursive_absolute(args[1])!=OK:quit(1);return
	for key in outputs:
		var writer:=FileAccess.open(args[1].path_join(key+".json"),FileAccess.WRITE)
		if writer==null:quit(1);return
		writer.store_string(JSON.stringify(outputs[key]))
		writer.close()
	quit()
