extends SceneTree
## Rebuild the original school equipment and combat samples for January skills.
const Adventures := preload("res://sim/school_return_adventures.gd")
const Courses := preload("res://sim/school_return_courses.gd")
const Jobs := preload("res://sim/school_job_eligibility.gd")
const Skills := preload("res://sim/school_personal_skills.gd")

func _init() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or DirAccess.dir_exists_absolute(args[1]):quit(2);return
	var source:Dictionary=Adventures.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var school:Dictionary=source.before
	if school.school.month!=13 or school.school.week!=5:quit(2);return
	for move in [[3,4,3],[15,-1,-1],[10,4,2],[18,-1,-1],[26,4,1]]:
		var moved:=Adventures.Return.move_member(school,{"kind":"student","member_id":move[0],"target_group":move[1],"target_slot":move[2]})
		if not moved.supported:printerr(moved);quit(1);return
		school=moved.after
	for pair in [[2,8],[9,17],[4,16],[32,1],[1,8],[14,7],[11,7],[28,7],[7,10]]:
		var changed:=Jobs.change_job(school,pair[0],pair[1])
		if not changed.supported:printerr(changed);quit(1);return
		school=changed.after
	var ledger:=Adventures.initial()
	var rules:=Adventures.rules()
	for k in 44:
		ledger=Adventures.advance(ledger,Adventures._mandatory_id(5+int(k/5),k%5+1))
		Adventures._open(ledger,5+int((k+1)/5),(k+1)%5+1,rules)
	var outputs:Dictionary={"before":school}
	for sample in ["spring","springward","warriors"]:
		var equipped:Dictionary=school
		var choices:Array={"spring":[[7,48]],"springward":[[16,33],[7,48],[21,33]],"warriors":[[16,3],[17,3],[20,5],[10,5],[21,3]]}[sample]
		for pair in choices:
			var change:=Skills.equip(equipped,pair[0],pair[1],0)
			if not change.supported:printerr(pair,change);quit(1);return
			equipped=change.after
		var choice:=Adventures.select(equipped,ledger,48)
		if not choice.supported:printerr(choice);quit(1);return
		var selected:Dictionary=choice.after
		for i in 5:
			var mode:=Courses.set_mode(selected,i,false)
			if mode.supported:selected=mode.after
		var plan:=Adventures.submit(selected,ledger)
		if not plan.supported:printerr(plan);quit(1);return
		outputs[sample+"-handoff"]=plan.handoff
		if sample=="springward":outputs["equipped"]=selected
		if sample=="warriors":
			outputs["warrior-equipment"]=selected
			var battle:=preload("res://sim/school_sortie_session.gd").new()
			if not battle.open(plan.handoff):printerr(battle.reason);quit(1);return
			var projected:Dictionary={}
			for pair in choices:
				var u:=battle.find_unit(pair[0])
				projected[str(pair[0])]={"items":u.input.equipped_items,"hp":u.limits.hp_max,"hp_recovery":u.recovery[0],"speed":u.combat.movement_rate,"attack_rate":u.combat.attack_rate,"armor":u.combat.armor,"body":u.combat.body,"magic_body":u.combat.magic_body,"magic_resist":u.combat.magic_resist,"mental":u.combat.mental}
			outputs["warrior-stats"]=projected
	if DirAccess.make_dir_recursive_absolute(args[1])!=OK:quit(2);return
	for key in outputs:
		var file:=FileAccess.open(args[1].path_join(key+".json"),FileAccess.WRITE)
		if file==null:quit(2);return
		file.store_string(JSON.stringify(outputs[key]))
		file.close()
	quit(0)
