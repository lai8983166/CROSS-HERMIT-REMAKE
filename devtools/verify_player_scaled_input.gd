extends SceneTree
## Confirm actual fractional stretch and the menu hitboxes using physical client coordinates.
var entry

func _initialize() -> void:
	call_deferred("_run")

func click(at: Vector2i) -> void:
	var mouse := InputEventMouseMotion.new()
	mouse.position = at
	root.push_input(mouse,false)
	for pressed in [true,false]:
		var button := InputEventMouseButton.new()
		button.position = at
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		root.push_input(button,false)

func ready_title() -> bool:
	var deadline := Time.get_ticks_msec()+20000
	while Time.get_ticks_msec() < deadline:
		if entry.screen=="title" and entry.current.allows_idle(): return true
		await process_frame
	return false

func validate(size: Vector2i) -> bool:
	var logical := Rect2(Vector2.ZERO,Vector2(1024,768))
	if DisplayServer.window_get_size() != size or entry.screen!="opening":
		printerr("Unexpected initial window ", DisplayServer.window_get_size(), " screen ", entry.screen)
		return false
	var s := size.y / 768.0
	var x := (size.x - 1024*s)*0.5
	var transform := root.get_final_transform()
	var art := Rect2i(transform*logical)
	if art!=Rect2i(int(x),0,int(1024*s),size.y) or is_equal_approx(s,1.0):
		printerr("Unexpected art rect ", art)
		return false
	# Compute physical clicks from the requested client size, independently of the runtime transform.
	for outside in [Vector2i(int(x)-1,size.y-1),Vector2i(art.end.x,size.y-1)]:
		click(outside)
		if entry.screen!="opening":
			printerr("Bar click skipped the opening: ",outside," logical ",transform.affine_inverse()*Vector2(outside))
			return false
	click(Vector2i(round(x+502*s),round(378*s)))
	if not await ready_title():
		printerr("In-picture click did not reach the ready title")
		return false
	click(Vector2i(round(x+313*s),round(539*s)))
	var until := Time.get_ticks_msec()+20000
	while entry.screen!="load" and Time.get_ticks_msec()<until: await process_frame
	if entry.screen!="load":
		printerr("Title did not open LOAD, last pointer ",entry.current.get("_pointer"))
		return false
	click(Vector2i(round(x+638*s),round(639*s)))
	if not await ready_title():
		printerr("Cancel did not return to the ready title")
		return false
	click(Vector2i(round(x+313*s),round(505*s)))
	until = Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<until:
		if entry.screen=="story" and not entry.current.chapter_card: break
		await process_frame
	if entry.screen!="story" or entry.current.chapter_card: return false
	var first: int = entry.cycle.player.cursor
	if not entry.current.page_text.begins_with("就在這被稱為愛爾梅納斯的大地一角，"): return false
	click(art.end-Vector2i.ONE)
	if entry.screen!="story" or entry.cycle.player.cursor<=first: return false
	print(JSON.stringify({"client":[size.x,size.y],"content":[art.position.x,art.position.y,art.size.x,art.size.y],
		"scale":s,"right_and_left_bar_ignore_skip":true,"loaded_and_canceled":true,"bottom_right_story_advance":true,
		"renderer":DisplayServer.get_name()}))
	return true

func _run() -> void:
	var requested := OS.get_cmdline_user_args()
	if requested.size()!=1 or requested[0] not in ["1280x720","1536x864"] or DisplayServer.get_name()!="Windows":
		quit(2)
		return
	var parts := requested[0].split("x")
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:
		quit(2)
		return
	await scene_changed
	entry=current_scene
	await process_frame
	var ok := await validate(Vector2i(int(parts[0]),int(parts[1])))
	if not ok: printerr("Scaled client input check failed at ",entry.screen)
	quit(0 if ok else 1)
