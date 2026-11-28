extends SceneTree
const Model:=preload("res://sim/school_playground.gd")
const Session:=preload("res://sim/school_sortie_session.gd")
const Gear:=preload("res://sim/school_january_gear.gd")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [2,3]:quit(2);return
	if args.size()==3:
		var before=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[2])))
		var flow:=preload("res://sim/school_postbattle_flow.gd").new()
		flow.bundle=before
		flow.phase="returned_school"
		flow.planning={"ledger":flow.Adventures.initial()}
		var routed:=flow.execute({"op":"return_gear","member_id":9,"item":66,"slot":0})
		if not routed.supported:printerr(routed);quit(1);return
		var taken:=Gear.equip(before,9,66,0)
		if not taken.supported:printerr(taken);quit(1);return
		var owned:Dictionary=taken.after
		if flow.bundle!=owned:quit(1);return
		if Gear.equip(owned,8,66,0).supported or Gear.equip(owned,9,95,3).supported:quit(1);return
		var replaced:=Gear.equip(owned,9,95,0)
		if not replaced.supported or ((int(replaced.after.item_flags[65])>>8)&15)>2:quit(1);return
		var removed:=Gear.equip(replaced.after,9,0,0)
		if not removed.supported or ((int(removed.after.item_flags[94])>>8)&15)>2:quit(1);return
	var handoff=Model.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var s:=Session.new()
	if not s.open(handoff):printerr(s.reason);quit(1);return
	var rows:={}
	for u in s.controlled_units():
		if u.input.equipped_items.all(func(i):return i==0):continue
		rows[str(u.instance_id)]={"items":u.input.equipped_items,"hp":u.limits.hp_max,"hp_recovery":u.recovery[0],"speed":u.combat.movement_rate,"attack_rate":u.combat.attack_rate,"armor":u.combat.armor,"body":u.combat.body,"magic_body":u.combat.magic_body,"magic_resist":u.combat.magic_resist,"mental":u.combat.mental,"evasion":u.combat.evasion,"range":u.combat.attack_range,"accuracy":u.combat.accuracy,"power":u.combat.power,"spread":u.combat.power_range}
	var writer:=FileAccess.open(args[1],FileAccess.WRITE)
	if writer==null or rows.is_empty():quit(1);return
	writer.store_string(JSON.stringify(rows))
	print(rows)
	quit(0)
