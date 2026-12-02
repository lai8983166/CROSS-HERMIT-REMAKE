extends SceneTree
## Read-only checks against source programs, the current party and actual NPC records.
const Field := preload("res://ui/player_first_battle_field.gd")
const View := preload("res://ui/player_sortie_battle.gd")
const UnitInfo := preload("res://ui/player_battle_unit_panel.gd")
const Campaign := preload("res://sim/school_native_campaign.gd")
const EscortFixture := preload("res://sim/tests/test_school_thirty_one_battle.gd")
const KEYPAD := {"N":8,"NE":9,"E":6,"SE":3,"S":2,"SW":1,"W":4,"NW":7}
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)


func _initialize() -> void: call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		printerr("Expected second-week SAVE and mapped image")
		quit(2);return
	var campaign := Campaign.new()
	if not campaign.load_origin(args[0]) or FileAccess.get_sha256(args[1]) != "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005":
		quit(2);return
	var image := FileAccess.get_file_as_bytes(args[1])
	var data := OS.get_environment("CROSS_HERMIT_DATA")
	if data.is_empty(): data=ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	for handoff in [campaign.departure(),EscortFixture.new()._handoff()]:
		var view := View.new()
		root.add_child(view)
		view.size=Vector2(1024,768)
		if not view.open(handoff,data): quit(2);return
		view.set_process(false)
		while view.stage in ["opening","notice"]: view._confirm()
		var field := view.field
		var s = view.session
		check(Field.selection_frames.size()==8 and Field.selection_offsets[0]==Vector2(-10,-77) and Field.selection_offsets[4]==Vector2(-3,-86),"original selected marker offsets")
		for u in s.units:
			var ground: Vector2 = field.origin+s.position(u)
			var which := image[0x215eac+u.character_id*2]
			var addr := 0x215e5c+which*4
			var center := Vector2(image.decode_s8(addr),image.decode_s8(addr+1))
			var half := Vector2(image[addr+2],image[addr+3])
			check(field.hit_rect(u)==Rect2(ground+center-half,half*2),"source hit rectangle %d"%u.character_id)
			var skin: Dictionary = s.catalog.skins[u.skin_key]
			var group := image.decode_s16(0x210538+8*u.job+4)+8
			var actions := image.decode_u32(0x20e850+4*group)-0x400000
			var programs := image.decode_u32(0x20f070+4*group)-0x400000
			for facing: String in KEYPAD:
				var native: int=KEYPAD[facing]
				if (u.character_id>=387 and u.character_id<=406) or (u.character_id>=411 and u.character_id<=414):
					native=[3,6,9,2][image[0x218568+u.side]]
				var column := image[0x210510+native]
				for action in ["idle","move"]:
					var row := 1 if action=="idle" else 3
					var cell := actions+2*(row*8+column)
					var program := image.decode_u16(programs+2*image[cell])
					var pose: Dictionary = skin.actions[action][Field.pose_slot(u,facing)]
					check([pose.block,pose.animation,pose.flags]==[program>>8,program&255,image[cell+1]&3],"source %d %s %s"%[u.character_id,action,facing])
		var party: Array = s.controlled_units()
		if s.scene_id==31:
			var expected := ["加德摩斯","派洛斯","休迪"]
			for i in 3:
				var id := 1237-i
				var member: Dictionary=s.find_unit(id)
				var record := String(s.source_actors[id].record_hex).hex_decode()
				var item := UnitInfo.details(s,member)
				check(item.name==expected[i] and item.job=="受傷的重戰士" and item.level==record[14] and item.attack.armor==record[77],"MAP31 escort panel %d"%id)
				view.pointer=view._roster_position(party.find(member))+Vector2(25,25)
				check(view._inspected_member()==member,"MAP31 roster inspection %d"%id)
				view.drag_start=view.pointer;view.drag_end=view.pointer;view._finish_selection(false)
				check(view.command_member==id and field.selection_ids==[id],"MAP31 escort order owner %d"%id)
			# Keep a selected student while hovering a visible chest. Only presentation changes.
			var chest: Dictionary=s.find_unit(1249)
			var status:=UnitInfo.details(s,chest)
			check(status.name=="寶箱" and status.area==16 and status.condition==UnitInfo.names.conditions[20],"MAP31 source condition and area")
			var first: Dictionary=party[0]
			var second: Dictionary=party[1]
			var old_cell: Vector2i=first.cell
			var old_from: Vector2i=first.from_cell
			first.cell=second.cell;first.from_cell=second.cell
			var at: Vector2=field.origin+s.position(second)+Vector2(0,-25)
			field.reveal()
			var front: Dictionary=field.pick_unit(at)
			check(not front.is_empty() and not field._drawn_before(front,first) and not field._drawn_before(front,second),"equal-depth hit chose a unit under the front sprite")
			first.cell=old_cell;first.from_cell=old_from
			var selected: Dictionary = s.find_unit(view.command_member)
			selected.source_state=4
			view._sync()
			check(view.command_member==-1 and field.selection_ids.is_empty(),"removed escort retained selection")
		else:
			check(s.scene_id==2 and party.size()==3,"actual second-week school")
			var spring: Dictionary=s.find_unit(1237)
			var chest: Dictionary=s.find_unit(1249)
			check(UnitInfo.details(s,spring).area==3 and UnitInfo.details(s,chest).area==16,"MAP02 facility panel uses two different source attack radii")
		print("MAP",s.scene_id," actors ",s.units.size()," party ",party.map(func(u):return u.instance_id))
		view._leave();view.free()
	print("Shared unit display: ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
