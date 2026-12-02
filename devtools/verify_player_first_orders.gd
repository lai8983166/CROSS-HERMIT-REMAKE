extends SceneTree
## Headless input/command regression for the ordinary first-week formation.
const Battle := preload("res://ui/player_first_battle.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
const Record := preload("res://sim/school_battle_record.gd")
var view := Battle.new()
var campaign := Campaign.new()
var failures: Array[String]=[]


func _initialize() -> void:call_deferred("run")


func check(accepted: bool, message: String) -> void:
	if not accepted:
		printerr(message)
		failures.append(message)


func click(point: Vector2, button:=MOUSE_BUTTON_LEFT) -> void:
	var event:=InputEventMouseButton.new()
	event.position=point
	event.button_index=button
	for down in [true,false]:
		event.pressed=down
		root.push_input(event,true)


func advance(ticks: int) -> void:
	for tick in range(0,ticks,2):
		if view.stage=="event":click(Vector2(512,336))
		view._process(1.0/30.0)


func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not campaign.load_origin(args[0]):quit(2);return
	root.content_scale_size=Vector2i(1024,768)
	root.size=Vector2i(1024,768)
	root.add_child(view)
	view.size=Vector2(1024,768)
	var data:=OS.get_environment("CROSS_HERMIT_DATA")
	if data.is_empty():data=ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	if not view.open(campaign.departure(),data):quit(2);return
	view.set_process(false)
	for i in 25:click(Vector2(702,487))
	check(view.stage=="notice" and not view.field.show_selection,"Notice displayed an active selection")
	# Rebuilt from the fixed native objective image by verify_player_first_sight.py.
	var hash_mask:=HashingContext.new()
	hash_mask.start(HashingContext.HASH_SHA256)
	hash_mask.update(view.field.visible_cells)
	check(hash_mask.finish().hex_encode()=="33efd39b2bca5e8f95f91495a77e52ca60faf252577e1ecd1e5c312af8b8c4cf","Initial sight bytes")
	for gate_id in [1247,1248,1249]:
		var cell: Vector2i=view.session.find_unit(gate_id).cell
		check(view.field.visible_cells[cell.y*view.session.field_width+cell.x]==1,"Friendly gate missing from sight")
	click(Vector2(512,336))
	var cells: Array=view.session.controlled_units().map(func(u):return u.cell)
	click(Vector2(26,56))
	click(Vector2(431,626))
	click(view.field_point(cells[0]),MOUSE_BUTTON_RIGHT)
	check(view.session.field_spell.get("skill")==57,"Barrier command")
	advance(140)
	check(view.session.find_unit(3).get("barrier_until",0)>view.session.elapsed,"Barrier release")
	click(Vector2(518,626))
	click(Vector2(431,626))
	click(view.field_point(cells[0]),MOUSE_BUTTON_RIGHT)
	check(view.session.field_spell.get("skill")==59,"Lightning command")
	click(Vector2(26,172))
	check(view.command_member==9 and not view.skill_modes.get(9,false),"Selection leaked between students")
	click(Vector2(518,626))
	click(Vector2(431,626))
	click(view.field_point(cells[2]),MOUSE_BUTTON_RIGHT)
	check(view.session.healing_spell.get("skill")==31 and view.session.find_unit(9).limits.mp==62,"Heal starts before release payment")
	advance(202)
	var restore_mp: int = view.session.find_unit(9).limits.mp
	click(Vector2(480,626))
	click(Vector2(431,626))
	click(view.field_point(cells[2]),MOUSE_BUTTON_RIGHT)
	check(view.session.healing_spell.get("skill")==29 and view.session.find_unit(9).limits.mp==restore_mp,"Restore starts before release payment")
	advance(164)
	var trace:=view.session.battle_trace()
	var fresh:=Battle.Sortie.new()
	check(Campaign._valid_trace(trace,false,true) and not Campaign._valid_trace(trace),"First-week Restore recording boundary")
	check(fresh.open(campaign.departure()),"Fresh sortie")
	check(Record.run_trace(fresh,trace).supported and fresh.battle_trace()==trace,"Replay consumed distinct field commands")
	check(fresh.find_unit(9).limits==view.session.find_unit(9).limits,"Replay reproduced caster resources")
	# Bounded local fixture for aimed clicking and the pending Restore impact.
	# The unmodified player-input replay above uses the original initial field.
	var enemy: Dictionary=view.session.enemies()[0]
	enemy.cell=cells[1]+Vector2i(4,0)
	enemy.from_cell=enemy.cell
	enemy.move_started_frame=-10000
	click(Vector2(26,114))
	click(Vector2(431,626))
	click(view.field_point(enemy.cell)-Vector2(0,20),MOUSE_BUTTON_RIGHT)
	check(view.session.aimed_skills.get(4,{}).get("skill")==20,"Poison arrow sprite targeting")
	advance(96)
	check(view.session.aimed_skills.get(4,{}).get("released",false),"Poison arrow release")
	var patient:=view.session.find_unit(9)
	patient.limits.hp=10
	patient.limits.mp=62
	view.session.poisoned_statues[9]={"caster":4,"expiry":view.session.elapsed+600,"next":view.session.elapsed+400,"damage":1}
	click(Vector2(26,172))
	click(Vector2(431,626))
	click(view.field_point(patient.cell),MOUSE_BUTTON_RIGHT)
	advance(148)
	check(patient.limits.hp>=16 and not view.session.poisoned_statues.has(9),"Restore HP and poison removal at impact")
	print("MAP01 first-week HUD, three gates, five skills and independent command replay: ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
