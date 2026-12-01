extends SceneTree
## Render synchronized witness images using the game's production cinematic node.
const Cinema := preload("res://ui/original_cinematic.gd")
const CHECKPOINTS := {
	"opening":[150,1800,4500,8200,12000,15100],
	"demo":[150,1800,4500,8200,12000,16500],
	"ending":[300,1500,5000,13000,19500,21200,23500]}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2,3]:
		printerr("Expected original DATA, output directory, and optional JSON of observed ticks")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1024,768)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var film := Cinema.new()
	film.size = Vector2(1024,768)
	viewport.add_child(film)
	var checkpoints: Dictionary = CHECKPOINTS.duplicate(true)
	if args.size()==3:
		var observed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
		if not observed is Dictionary:
			quit(2)
			return
		for kind in observed:
			if not checkpoints.has(kind): continue
			for value in observed[kind]:
				var index := int(value)
				if index not in checkpoints[kind]: checkpoints[kind].append(index)
			checkpoints[kind].sort()
	var rendered := 0
	for kind in checkpoints:
		if not film.start(args[0],kind):
			printerr("Missing source: ",kind)
			quit(1)
			return
		film.set_process(false)
		for index in checkpoints[kind]:
			film._process((index+0.01)/60.0-film.elapsed)
			await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image()
			if image == null or image.is_empty():
				printerr("Rendered viewport unavailable")
				quit(1)
				return
			image.resize(256,192,Image.INTERPOLATE_LANCZOS)
			if image.save_png(args[1].path_join("%s-%05d.png"%[kind,index]))!=OK:
				quit(1)
				return
			rendered += 1
		film.stop()
	var result := FileAccess.open(args[1].path_join("finished.txt"),FileAccess.WRITE)
	result.store_line("%d GPU-rendered frames at original script ticks" % rendered)
	quit()
