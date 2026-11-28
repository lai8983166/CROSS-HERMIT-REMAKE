extends SceneTree
## Derive the first free 13/5 school state from the validated final campaign.
const Model := preload("res://sim/school_playground.gd")
const FINAL_SHA := "deca0122f6ae5f19bf0c8a29decdee04c5baee0a3a097ae2825aaa94b32a8906"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=FINAL_SHA or FileAccess.file_exists(args[1]):quit(2);return
	var source: Dictionary=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var model := Model.new()
	if not model.start().supported:quit(1);return
	for i in source.commands.size():
		var result := model.execute(source.commands[i])
		if not result.supported:printerr(i,result);quit(1);return
		if i<1615 or model.stage()!="returned_school":continue
		var bundle: Dictionary=model.read_postbattle().bundle
		if [bundle.school.month,bundle.school.week]!=[13,5]:continue
		if bundle.school.adventure_gate!=0 or not model.save_file(args[1]).supported:quit(1);return
		print("13/5 reached with ",i+1," campaign commands. State ",model.export_save().state_sha256)
		quit(0);return
	quit(1)
