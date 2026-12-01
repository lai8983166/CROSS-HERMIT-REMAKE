extends SceneTree

const Mods := preload("res://sim/mod_loader.gd")
const Personal := preload("res://sim/school_personal_skills.gd")
const Model := preload("res://sim/school_playground.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func write(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var root_path := OS.get_cmdline_user_args()[0]
	var model := Model.new()
	check(Mods.reload_packages(root_path) == "", "empty directory")
	check(model.start().supported, "start school")
	var legacy := model.export_save()
	var titles: Array = Mods.read_data(Personal.TITLES)
	var original: String = titles[0]
	titles[0] = "first"
	write(root_path + "/a/data/" + Mods.TITLES,titles)
	titles[0] = "second"
	write(root_path + "/b/data/" + Mods.TITLES,titles)
	var walk := {"blocked_terrain":[3],"blocked_variant":[],"blocked_objects":"nonzero"}
	check(Mods._valid(Mods.WALK,{"blocked_terrain":[],"blocked_variant":[],"blocked_objects":[]}),"empty block list")
	check(not Mods._valid(Mods.WALK,{"blocked_terrain":[1.5],"blocked_variant":[],"blocked_objects":{}}),"reject malformed rules")
	write(root_path + "/a/data/" + Mods.WALK,walk)
	check(Mods.reload_packages(root_path) == "", "valid packages")
	check(Personal.skill_name(1) == "second", "priority in school")
	var battle := preload("res://sim/battle.gd").start({},1)
	check(battle.walk_rules == walk, "battle rules in new battle")
	var saved := model.export_save()
	var path := root_path + "/explicit-save.json"
	check(Mods.school_save_path(Model.SAVE_PATH) != Model.SAVE_PATH and model.save_file(path).supported,"mod save slot")
	check(saved.mods.size() == 2 and model.restore_text(JSON.stringify(saved)).supported,"mod save replay")
	check(not model.restore(legacy).supported,"legacy mismatch")
	write(root_path + "/b/data/" + Mods.TITLES,[])
	check(Mods.reload_packages(root_path) != "" and Personal.skill_name(1) == "second","atomic invalid reload")
	titles[0] = "updated"
	write(root_path + "/b/data/" + Mods.TITLES,titles)
	check(Mods.reload_packages(root_path) == "" and Personal.skill_name(1) == "updated","hot reload")
	check(not model.restore(saved).supported,"modified package mismatch")
	check(not model.save_file(path).supported and not FileAccess.file_exists(path + ".corrupt"),"preserve mismatched file")
	check(Mods.reload_packages(root_path + "/empty") == "" and Personal.skill_name(1) == original,"disable")
	check(model.restore(legacy).supported,"legacy restore")
	var school = load("res://school_playground.tscn").instantiate()
	school.auto_load = false
	root.add_child(school)
	var button: Button
	for item in school.find_children("*","Button",true,false):
		if item.text == "模组": button = item
	check(button != null,"school mod button")
	if button:
		button.pressed.emit()
		for dialog in school.get_children():
			if dialog is AcceptDialog and dialog.title == "模组":
				dialog.custom_action.emit("reload")
				check(dialog.dialog_text.contains("已载入"),"school reload action")
				dialog.confirmed.emit()
				break
	school.queue_free()
	if not failed: print("M6_MODS_OK")
	quit(1 if failed else 0)
