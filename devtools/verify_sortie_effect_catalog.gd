extends SceneTree
## Walk every resource on the actual sortie light node; --pixels also needs a rendered viewport.
const Light := preload("res://ui/sortie_light.gd")
const Atlas := preload("res://ui/original_ui_atlas.gd")
const BACKGROUND := Color8(37, 53, 71)
const CENTER := Vector2i(100, 150)
var low := Node2D.new()
var light := Light.new()
var view := SubViewport.new()


func _initialize() -> void:
	call_deferred("run")


func fail(message: String) -> bool:
	printerr(message)
	return false


func check_catalog() -> bool:
	var steps := 0
	var layers := 0
	for key: String in light.table.clips:
		if not light._load_clip(key):return fail("could not decode EFCT " + key)
		var tick := 0
		for step: Dictionary in light.table.clips[key].steps:
			light.layers.clear()
			light.append_clip(key, tick, CENTER)
			light.present(low)
			if light.layers.size() != step.layers.size():return fail("layer count in " + key)
			var indices := [0, 0]
			for group in 15:
				for row: Array in step.layers:
					if int(row[5]) != group:continue
					var band := 0 if group < 7 else 1
					var parent: Node2D = low if band == 0 else light
					var sprite := parent.get_child(indices[band]) as Sprite2D
					if not sprite.visible or sprite.texture != light.textures[int(row[0])]:
						return fail("sprite visibility or order in " + key)
					var origin := Vector2(row[1], row[2])
					if row[3]:origin.x = -origin.x - sprite.texture.get_width()
					if row[4]:origin.y = -origin.y - sprite.texture.get_height()
					if sprite.position != Vector2(CENTER) + origin or sprite.flip_h != bool(row[3]) or sprite.flip_v != bool(row[4]):
						return fail("sprite placement in " + key)
					if (sprite.material == light.material) != (int(row[6]) == 2) or sprite.self_modulate.a8 != int(row[7]):
						return fail("blend or opacity in " + key)
					indices[band] += 1
			for band in 2:
				var parent: Node2D = low if band == 0 else light
				for index in range(indices[band], parent.get_child_count()):
					if (parent.get_child(index) as Sprite2D).visible:return fail("stale sprite in " + key)
			tick += int(step.duration_ticks)
			steps += 1
			layers += step.layers.size()
		if tick != int(light.table.clips[key].duration):return fail("duration in " + key)
	print("EFCT programs ", light.loaded.size(), ", source frames ", light.textures.size(),
		", steps ", steps, ", layer appearances ", layers)
	return [light.table.skills.size(), light.loaded.size(), light.textures.size(), steps, layers] == [612, 142, 1422, 1949, 3669]


func check_pixels() -> bool:
	# 3059 tick 44 includes an opaque sprite, upper additive sprite at 127/255,
	# and lower additive sprite at 178/255. The expected stack is in source group order.
	var rows := [[291, -45, -24, 2, 178], [1197, 6, -36, 0, 255], [146, -9, -43, 2, 127]]
	var archive := FileAccess.open(light.archive, FileAccess.READ)
	archive.seek(8 + 4 * 6)
	var images := Atlas.load_images(light.archive, [291, 1197, 146], archive.get_32())
	if images.size() != 3:return fail("missing pixel reference")
	var expected := Image.create_empty(view.size.x, view.size.y, false, Image.FORMAT_RGBA8)
	expected.fill(BACKGROUND)
	for row: Array in rows:
		var bitmap: Image = images[row[0]]
		var filled := 0
		for y in bitmap.get_height():
			for x in bitmap.get_width():
				var color := bitmap.get_pixel(x, y)
				var p := CENTER + Vector2i(row[1] + x, row[2] + y)
				if color.a8 == 0 or not Rect2i(Vector2i.ZERO, view.size).has_point(p):continue
				if row[3] == 2:
					color = (expected.get_pixelv(p) + color * (row[4] / 255.0)).clamp()
				color.a = 1.0
				expected.set_pixelv(p, color)
				filled += 1
		if filled == 0:return fail("empty pixel witness for frame %s" % row[0])
	light.layers.clear()
	light.append_clip("3059", 44, CENTER)
	light.present(low)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var actual := view.get_texture().get_image()
	if actual == null or actual.get_size() != view.size:return fail("viewport readback failed")
	var changed := 0
	for y in view.size.y:
		for x in view.size.x:
			var a := actual.get_pixel(x, y)
			var b := expected.get_pixel(x, y)
			if b != BACKGROUND:changed += 1
			if maxi(absi(a.r8-b.r8), maxi(absi(a.g8-b.g8), absi(a.b8-b.b8))) > 2:
				return fail("EFCT 3059 pixel %d,%d expected %s got %s" % [x, y, b.to_html(), a.to_html()])
	print("EFCT 3059 mixed-mode readback: ", changed, " painted pixels on opaque background")
	return changed > 0


func run() -> void:
	view.size = Vector2i(256, 192)
	view.disable_3d = true
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var backdrop := ColorRect.new()
	backdrop.size = view.size
	backdrop.color = BACKGROUND
	view.add_child(backdrop)
	view.add_child(low)
	view.add_child(light)
	var data := OS.get_environment("CROSS_HERMIT_DATA")
	if data.is_empty():data = ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA")
	var ok := light.configure(data) and check_catalog()
	if ok and "--pixels" in OS.get_cmdline_user_args():
		if DisplayServer.get_name() == "headless":ok = fail("--pixels requires a rendered viewport")
		else:ok = await check_pixels()
	quit(0 if ok else 1)
