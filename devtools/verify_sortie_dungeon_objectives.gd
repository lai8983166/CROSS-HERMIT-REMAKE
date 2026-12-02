extends SceneTree
## Region 1 is a dungeon exit in January. MAP31 uses the same ID for its escort objective.
const Objectives := preload("res://ui/sortie_map_objectives.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
const Roles := preload("res://sim/all_result_role_replay.gd")
const SOURCES := [
	[37,"53d508739a67ee37539fad1d1c5f5468076a25dafdd38faa9da5cdaf7cc266f9",4625,"地下迷宮出口"],
	[48,"4927063a01d19f03db0ecc47b3b9e6804a7b38b32a357ff78632751008002dbf",5392,"地下迷宮出口"],
	[31,"e3769cdba268534ebd3a2f887566f5b9a52d8844bc131d5869d78a8d023ce348",8362,"西南撤退区"],
]

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=SOURCES.size():quit(2);return
	for index in SOURCES.size():
		var row:Array=SOURCES[index]
		if FileAccess.get_sha256(args[index])!=row[1]:quit(2);return
		var handoff:Dictionary
		if row[0]==31:
			var campaign:=Campaign.new()
			if not campaign.load_origin(args[index]):quit(1);return
			handoff=campaign.departure()
		else:
			handoff=Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[index])))
		var battle:=Campaign.Sortie.new()
		if not battle.open(handoff) or battle.scene_id!=row[0]:quit(1);return
		var menu:=PopupMenu.new()
		Objectives.populate(battle,menu,{})
		var labels: Array=[]
		for item in menu.item_count:
			if menu.get_item_id(item)==1:labels.append(menu.get_item_text(item))
		var cell_index:int=row[2]
		var goal:=Vector2((cell_index%battle.field_width)*32+16,(cell_index/battle.field_width)*16+8)
		var ok:=labels==[row[3]] and Objectives.position(battle,1)==goal
		menu.free()
		battle.close()
		if not ok:printerr("MAP",row[0]," region 1 ",labels);quit(1);return
		print("MAP",row[0]," region 1: ",labels[0]," at ",goal)
	quit(0)
