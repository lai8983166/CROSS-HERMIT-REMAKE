extends "verify_shared_sortie_orders.gd"
## The reference digest comes from verify_sortie_flinch.py.
const EXPECTED := "18b1126107232fca465283bdb576c8c82283f3caa6f6bc20535341f8c838745c"
const KEYPAD := ["","SW","S","SE","W","","E","NW","N","NE"]

func pixel_hash(skin: Dictionary, index: int, entry: Dictionary, raw: PackedByteArray) -> String:
	var image: Image
	if entry.has("file_sha256"):
		image=Image.new()
		var path:=String(entry.file)
		if not path.begins_with("res://"):path="res://assets/school_field/"+path
		image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	else:
		image=view.field.Flinch.image(raw,index,skin.palette_variant)
	var sha:=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(image.get_data())
	return sha.finish().hex_encode()

func verify_poses() -> void:
	var field:=view.field
	var sha:=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	for id in [3,4,9]:
		var unit:=view.session.find_unit(id).duplicate()
		var skin: Dictionary=view.session.catalog.skins[unit.skin_key]
		var path:=field.Flinch.root.path_join("DXANIM").path_join(String(skin.source.local_file).get_file().to_upper())
		var raw:=FileAccess.get_file_as_bytes(path)
		var pixels:={}
		unit.flinch_clock=101
		unit.visual="idle"
		for action in [8,9]:
			unit.flinch_action=action
			for direction in [1,2,3,4,6,7,8,9]:
				unit.flinch_facing=KEYPAD[direction]
				for age in 62:
					var hit:=field.flinch_pose(unit,skin,101+age)
					if not check(not hit.is_empty(),"missing hit"):return
					var picked:=field.pose_step(hit.pose,hit.action,hit.ticks)
					var layer: Dictionary=picked.step.layers[0]
					var entry: Dictionary=hit.skin.frames[str(layer.frame)]
					if not pixels.has(layer.frame):pixels[layer.frame]=pixel_hash(skin,layer.frame,entry,raw)
					var point:=Vector2i(field.Anim.layer_rect(entry,layer).position)
					var flip:=field.Anim.combined_flip(layer,hit.pose.flags)
					if flip.x:point.x = -point.x
					if flip.y:point.y = -point.y
					var line:="%d,%d,%d,%d,%d,%d,%d,%s\n"%[unit.job,action,direction,age,layer.frame,point.x,point.y,pixels[layer.frame]]
					sha.update(line.to_utf8_buffer())
	var digest:=sha.finish().hex_encode()
	check(digest==EXPECTED,"2976 original frame, anchor and pixel submissions "+digest)
	print("MAP",view.session.scene_id," flinch ",digest)

func verify_window(u: Dictionary) -> void:
	var field:=view.field
	click(view.mini_point(u.cell))
	motion(Vector2(710,400))
	view._sync()
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var area:=Rect2i(Vector2i((field.global_position+field.origin+view.session.position(u)).floor())-Vector2i(48,90),Vector2i(96,96))
	var actual:=root.get_texture().get_image().get_region(area)
	var start: int=u.flinch_clock
	u.erase("flinch_clock")
	field.actors.get_child(field.paint_units.find(u)).queue_redraw()
	await RenderingServer.frame_post_draw
	var idle:=root.get_texture().get_image().get_region(area)
	u.flinch_clock=start
	var changed:=0
	for y in area.size.y:
		for x in area.size.x:
			if actual.get_pixel(x,y)!=idle.get_pixel(x,y):changed+=1
	check(changed>100,"visible difference from idle")
	print("MAP2 flinch changed pixels ",changed)

func exercise(_handoff: Dictionary) -> void:
	verify_poses()
	var s=view.session
	if s.scene_id!=2:return
	var u: Dictionary=s.find_unit(4)
	var stopped_foot:=Vector2i.ZERO
	var cues: Array=[]
	view.effects_audio.sound_started.connect(func(slot):
		if slot==67:cues.append(s.elapsed))
	# nativeExchange first sees the request at 130, on the second clock.
	for clock in range(2,1305,2):
		if clock==102:
			for id in [3,4,9]:check(s.command_student_ai(id,3),"standby")
		if clock==130:
			for id in [3,4,9]:check(s.move_on_second_clock(id,Vector2i(32,118)),"exit")
		s.tick()
		if clock==1054:
			if not check(u.get("flinch_clock")==1051 and u.flinch_action==8 and u.flinch_facing=="W" and u.limits.hp==62,"real interruption"):return
			print("MAP2 selected action ",u.flinch_action," facing ",u.flinch_facing)
			if DisplayServer.get_name()!="headless":await verify_window(u)
		if clock==1098:
			var hit:=view.field.flinch_pose(u,s.catalog.skins[u.skin_key],clock)
			check(hit.action=="basic_recover" and hit.ticks==1,"recovery at 1097")
		if clock==1114:stopped_foot=u.native_pixel_fp
		if clock==1116:
			var hit:=view.field.flinch_pose(u,s.catalog.skins[u.skin_key],clock)
			check(u.native_pixel_fp!=stopped_foot and u.visual=="move" and hit.is_empty(),"moving foot replaces the held pose")
		if clock==1118:check(not u.has("flinch_clock"),"next controller pass clears the stopped pose")
		if clock==1256:
			var guard: Dictionary=s.find_unit(1207)
			check(view.field.patrol_attack_start(guard)==1255,"odd attack start")
			var skin: Dictionary=s.catalog.skins[guard.skin_key]
			var pose: Dictionary=skin.actions.attack[view.field.pose_slot(guard,guard.facing)]
			for pair in [[4,[63]],[5,[64]],[22,[66]],[23,[2,67]],[26,[3,67]],[30,[68]],[47,[6]]]:
				var layers: Array=view.field.patrol_layers(pose,pair[0])
				check(layers.map(func(layer):return layer.frame)==pair[1],"attack layers at %d"%pair[0])
	print("Guard WAV 67 at ",cues)
	check(cues.count(1050)==1 and cues.count(1278)==1 and 1048 not in cues,"strike sounds on first completed update")
