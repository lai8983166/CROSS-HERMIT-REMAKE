extends "verify_shared_sortie_skills.gd"

func wall_frame() -> Image:
	view.field.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func exercise(_handoff: Dictionary) -> void:
	var field := view.field
	var session := view.session
	var first: bool = session.scene_id == 1
	var wall := session.find_unit(1248 if first else 1243)
	var cell: Vector2i = wall.cell
	var role := int(wall.character_id)
	if not check(role == (411 if first else 412),"light wall identity"): return
	var pose: Dictionary = session.catalog.skins[wall.skin_key].actions.idle[field.pose_slot(wall,wall.facing)]
	for step in pose.steps:
		var count := 1 if step.duration_ticks==64 else 2
		if not check(step.layers.size()==count,"wall pulse and resting layers"): return
		for i in count:
			var layer: Dictionary = step.layers[i]
			if not check((int(layer.flags)&3)==2 and layer.palette==[127,255][i],"wall blend and intensity"): return
	if not first:
		print("MAP02 wall 412 resting and pulsing descriptors matched")
		return

	# The original gate-center observation starts with student 3 three rows north.
	select_role(3)
	click(view.mini_point(cell))
	var north := cell+Vector2i(0,-3)
	click(view.field_point(north),MOUSE_BUTTON_RIGHT)
	var student := session.find_unit(3)
	for tick in 2200:
		if student.cell==north and student.path.is_empty(): break
		ticks(1)
	if not check(student.cell==north and field._drawn_before(student,wall),"reach the north side, behind the wall"): return

	# An occupied endpoint is reassigned, but the neighbouring live wall cell is traversable.
	click(view.field_point(cell),MOUSE_BUTTON_RIGHT)
	var entered := false
	for tick in 600:
		ticks(1)
		if student.cell.y==cell.y and absi(student.cell.x-cell.x)<=1:
			entered=true
		if entered and student.cell.y>cell.y: break
	if not check(entered and student.cell.y>cell.y and field._drawn_before(wall,student),"cross to the front of a live friendly wall"): return
	print("MAP01 student 3 crossed the friendly wall and reversed draw order")
	if DisplayServer.get_name()=="headless": return

	motion(Vector2(710,400))
	var drawn := await wall_frame()
	var index := field.ordered.find(wall)
	if not check(index>=0,"wall is visible"): return
	var layer := field.actors.get_child(index) as Node2D
	if not check(layer.material==field.wall_material and field.wall_material.blend_mode==CanvasItemMaterial.BLEND_MODE_ADD,"wall has its own additive material"): return
	layer.hide()
	await RenderingServer.frame_post_draw
	var background := root.get_texture().get_image()
	layer.show()
	var feet := Vector2i((field.global_position+field.origin+session.position(wall)).floor())
	# A single additive wall cannot make an opaque background pixel darker.
	# Test the interior, away from adjacent wall segments and the HUD bars.
	var brighter := 0
	var darker := 0
	for y in range(-72,-12):
		for x in range(-12,12):
			var p := feet+Vector2i(x,y)
			var a := drawn.get_pixelv(p)
			var b := background.get_pixelv(p)
			if a.r8<b.r8-1 or a.g8<b.g8-1 or a.b8<b.b8-1: darker+=1
			if a.r8>b.r8+3 or a.g8>b.g8+3 or a.b8>b.b8+3: brighter+=1
	check(darker==0 and brighter>500,"wall brightens the surface behind it")
	print("MAP01 wall interior ",brighter," brighter, ",darker," darker")
