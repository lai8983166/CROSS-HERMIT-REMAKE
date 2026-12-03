extends SceneTree
## Exercises the rendered MAP01 controller with ordinary game inputs and a real first-week save.
const BattleView := preload("res://ui/player_first_battle.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
var failures: Array[String]=[]
var campaign := Campaign.new()
var battle: BattleView
var confirmed := 0
var titles := 0
var data_root := ""


func _initialize() -> void:call_deferred("run")


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures.append(detail)
		printerr(detail)


func click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event:=InputEventMouseButton.new()
	event.position=point
	event.button_index=button
	for down in [true,false]:
		event.pressed=down
		root.push_input(event,true)


func begin() -> bool:
	if is_instance_valid(battle):battle.free()
	battle=BattleView.new()
	root.add_child(battle)
	battle.size=Vector2(1024,768)
	battle.loot_preview=campaign.loot_groups
	battle.result_slots=campaign.result_slots
	battle.result_confirmed.connect(func(_s):confirmed+=1)
	battle.title_requested.connect(func():titles+=1)
	if not battle.open(campaign.departure(),data_root):return false
	battle.set_process(false)
	check(battle.session.controlled_units().map(func(u):return u.character_id)==[3,4,9],"Incorrect first week deployment")
	check(battle.dialogue.reader.boards.get(8)==3 and battle.dialogue.reader.panel_text[8]==["老師……？"],"First speaker/line")
	for i in 25:click(Vector2(702,487))
	check(battle.stage=="notice" and battle.session.elapsed==0,"Opening clock or objective announcement")
	click(Vector2(512,336))
	check(battle.stage=="active","Objective did not hand off to tactical control")
	return true


func order_units(cells: Array) -> void:
	for i in cells.size():
		click(Vector2(26,56+58*i))
		click(battle.mini_point(cells[i]))
		click(battle.field_point(cells[i]),MOUSE_BUTTON_RIGHT)
		check(battle.session.find_unit([3,4,9][i]).destination==cells[i],"Rejected move to %s"%cells[i])


func play(grade: int, cells: Array) -> void:
	if not begin():check(false,"Cannot start sortie");return
	order_units(cells)
	for tick in 40000:
		if battle.stage in ["event","ending"]:click(Vector2(702,487))
		else:battle._process(1.0/30.0)
		if battle.stage=="verdict":break
	if battle.stage!="verdict":check(false,"Mission did not reach verdict");return
	var s:=battle.session
	var facts:=s.result_inputs()
	var deaths:=0
	var kills:=0
	for member in facts.units:
		deaths+=int(member.status_field_ae)
		kills+=int(member.count_field_aa)
	check(s.native_score.task_grade==grade,"Unexpected grade %s, expected %d"%[s.native_score.task_grade,grade])
	if grade==1:
		check(s.native_score.total_delta==16533 and kills==0 and deaths==0,"Perfect score/participants")
		check(s.one_mission.escaped>0 and s.one_mission.wave_index==4,"Missing retreating enemies or waves")
	if grade==5:check(deaths==3 and s.ending_sub==14,"Missing defeat dialogue")
	click(Vector2(510,336))
	check(battle.stage=="results" and battle.result_loot.size()==7,"Missing actual reward groups")
	var before:=confirmed
	click(Vector2(10,10))
	check(before==confirmed,"Click outside Continue advanced Results")
	click(Vector2(520,727))
	check(confirmed==before+1 and battle.stage=="closed","Result confirmation")
	print("MAP01 grade=",grade," clock=",s.elapsed," kills=",kills," defeats=",deaths," delta=",s.native_score.total_delta)


func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not campaign.load_origin(args[0]):
		printerr("Pass the original three-student first-week v7 save.")
		quit(2)
		return
	root.content_scale_size=Vector2i(1024,768)
	root.size=Vector2i(1024,768)
	data_root=OS.get_environment("CROSS_HERMIT_DATA")
	if data_root.is_empty():data_root=ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	if not begin():check(false,"Cannot open T0001");quit(1);return
	click(Vector2(48,12))
	check(battle.stage=="retreat","Missing retreat confirmation")
	click(Vector2(456,390))
	check(battle.stage=="active" and titles==0,"Cancel retreat")
	click(Vector2(48,12))
	click(Vector2(568,390))
	for i in 8:battle._process(1.0/30.0)
	check(titles==1 and confirmed==0 and battle.stage=="closed","Retreat did not return to title")
	play(1,[Vector2i(15,38),Vector2i(47,38),Vector2i(31,27)])
	play(3,[])
	play(5,[Vector2i(28,72),Vector2i(30,72),Vector2i(27,72)])
	check(confirmed==3 and titles==1,"Outcome routing")
	quit(0 if failures.is_empty() else 1)
