extends SceneTree

var entry
var failed:=false

func _initialize() -> void:call_deferred("_run")

func brightness() -> float:
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var total:=0.0
	for y in range(4,image.get_height(),8):
		for x in range(4,image.get_width(),8):
			total+=image.get_pixel(x,y).g
	return total

func verify(route:String, outgoing:bool) -> void:
	var fade=entry.scene_fade
	fade.set_process(false)
	if not fade.visible or fade.outgoing!=outgoing:
		printerr("missing transition ",route)
		failed=true
		return
	var levels:Array[float]=[await brightness()]
	for i in (4 if outgoing else 2):
		fade._process(16.0/60)
		levels.append(await brightness())
	print(route," ",levels)
	var mid:=2 if outgoing else 0
	if levels[mid]>1 or levels[mid+1]<=1 or levels[mid+2]<=levels[mid+1] or fade.visible or fade.previous!=null:failed=true
	if outgoing and not (levels[0]>levels[1] and levels[1]>1):failed=true

func _run() -> void:
	if DisplayServer.get_name()=="headless":quit(2);return
	entry=load("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	await process_frame
	entry._title()
	await brightness()
	entry._open_load(false)
	await verify("title to load",false)
	entry._load_slot(OS.get_cmdline_user_args()[0])
	await verify("load to school",true)
	entry._depart()
	entry.current.set_process(false)
	await verify("school to battle",true)
	quit(1 if failed else 0)
