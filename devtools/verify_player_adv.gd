extends SceneTree
## Exercise the player controls against native KEYWAIT counts and board/table geometry.
const Player := preload("res://sim/school_ybc_player.gd")
const Story := preload("res://ui/player_story.gd")
const Office := preload("res://ui/player_workroom.gd")
var failures := PackedStringArray()
var checks := 0
var requested := 0
var choice := -1


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok: failures.append(detail)


func mouse(point: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.position = point
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	root.push_input(press,true)
	press.pressed = false
	root.push_input(press,true)


func _run() -> void:
	var profile := OS.get_environment("CROSS_HERMIT_TEST_PROFILE").replace(String.chr(92),"/").simplify_path()
	if not profile.is_absolute_path() or not OS.get_user_data_dir().replace(String.chr(92),"/").begins_with(profile + "/"):
		printerr("An isolated Godot user directory is required.")
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1360,768)
	var assets := ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA").simplify_path()
	var reader := Player.new()
	reader.native_page_waits = true
	var view := Story.new()
	view.data_root = assets
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	view.proceed.connect(func(): requested += 1)
	view.choice_selected.connect(func(index): choice = index)
	mouse(Vector2(30,400))
	check(requested == 0,"letterbox does not turn the chapter card")
	mouse(Vector2(500,400))
	check(requested == 1 and view.card != null and view.frame != null,"chapter card accepts a press")
	var counts := {}
	var simultaneous := false
	for start_id in ["003","006","007","008","009"]:
		reader.start(start_id)
		while reader.status == "page":
			view.show_page(reader)
			if reader.page_indices.is_empty():
				check(false,"missing text at native wait")
				break
			if reader.new_text.size() > 1: simultaneous = true
			counts[reader.chapter] = counts.get(reader.chapter,0) + 1
			if counts[reader.chapter] == 1:
				match reader.chapter:
					"003":
						check(reader.page_indices == [0,1,2] and reader.background == -1 and reader.panels.keys() == [1],"opening narration")
					"004":
						check(reader.background == 118 and reader.boards[7] == 127,"first hermit portrait")
					"006":
						check(reader.background == 2 and reader.panels.has(2) and reader.boards[6] == 101,"both first-week exit panels")
					"009":
						check(reader.background == 8 and reader.boards[10] == 3 and reader.speaker == "帕彌菈","second-week exit portrait")
				await process_frame
			reader.advance()
		check(reader.status == "end","chapter ended " + start_id)
	check(counts == {"003":153,"004":16,"005":9,"006":141,"007":43,"008":73,"009":13},"native KEYWAIT counts " + str(counts))
	check(simultaneous,"one native wait can present two speakers")
	for key in view.layout.backgrounds:
		check(view.adv_texture(view.layout.backgrounds[key]) != null,"original background " + key)
	for actor in view.layout.actors.values():
		check(view.adv_texture(actor.body) != null and view.adv_texture(actor.portrait) != null,"original character assets " + actor.body)
	reader.start("309")
	while reader.status == "page": reader.advance()
	check(reader.status == "menu","chapter with real choice reaches its menu")
	if reader.status == "menu":
		view.show_page(reader)
		mouse(Vector2(168 + 510,view._choice_box(1).get_center().y))
		check(choice == 1,"wide-screen menu click selects the second original answer")
	root.remove_child(view)
	view.free()
	for week in [1,2]:
		var office := Office.new()
		office.week = week
		office.background_id = 6 if week == 1 else 8
		office.data_root = assets
		root.add_child(office)
		office.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		office.school_requested.connect(func(): requested += 1)
		await process_frame
		check(office.sheets.size() == 3 and office.terms.size() == (12 if week == 1 else 14),"workroom and date-specific glossary")
		mouse(Vector2(168 + 726,742))
		check(office.map_open,"original map button")
		mouse(Vector2(168 + 375,108))
		check(office.place == 0 and office._display_lines()[0] == "黃金獵場","map location and native description")
		mouse(Vector2(168 + 76,85))
		check(office.word == 0 and office._display_lines() == office.terms[0].lines,"date-specific glossary input")
		mouse(Vector2(168 + 110,680))
		check(not office.map_open,"map back")
		var before := requested
		mouse(Vector2(1355,741))
		mouse(Vector2(168 + 846,741))
		check(requested == before,"workroom outer edge and side bar")
		mouse(Vector2(168 + 917,741))
		check(requested == before + 1,"original school exit")
		root.remove_child(office)
		office.free()
	print(JSON.stringify({"checks":checks,"waits":counts,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
