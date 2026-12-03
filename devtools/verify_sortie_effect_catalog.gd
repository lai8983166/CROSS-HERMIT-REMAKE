extends SceneTree
## Walk every resource on the actual sortie light node; --pixels also needs a rendered viewport.
const Light := preload("res://ui/sortie_light.gd")
const Atlas := preload("res://ui/original_ui_atlas.gd")
const BACKGROUND := Color8(37, 53, 71)
const CENTER := Vector2i(100, 150)
var field := preload("res://ui/player_first_battle_field.gd").new()
var low := field.low_light
var light := field.light
var unit := {"instance_id":3, "character_id":3, "side":0, "skin_key":"job10_v3", "visual":"idle",
	"visual_started_frame":0, "facing":"S", "from_cell":Vector2i.ZERO, "cell":Vector2i.ZERO, "move_started_frame":0}
var front: Dictionary
var view := SubViewport.new()


func _initialize() -> void:
	call_deferred("run")


func fail(message: String) -> bool:
	printerr(message)
	return false


func check_catalog() -> bool:
	var steps := 0
	var layers := 0
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var texture_ids := {}
	var keys: Array = light.table.clips.keys().map(func(k):return int(k))
	keys.sort()
	for program: int in keys:
		var key := str(program)
		if not light._load_clip(key):return fail("could not decode EFCT " + key)
		for slot in [0,1,4]:
			var tick := 0
			for step: Dictionary in light.table.clips[key].steps:
				light.begin_frame()
				light.append_clip(key, tick, CENTER, unit, slot)
				var hosts := field._refresh_actor_layers()
				light.present(low, hosts)
				var actor: Node2D = hosts[3]
				digest.update(PackedInt32Array([program,slot,tick]).to_byte_array())
				for band in [low, actor.get_child(0), actor, actor.get_child(1), light]:
					if band == actor:
						digest.update(PackedInt32Array([2,1,12,-20,-55,0,255]).to_byte_array())
						continue
					var bucket := 3 if band == low else 1 if band == light else 2
					for child in band.get_children():
						var sprite := child as Sprite2D
						if not sprite.visible:continue
						if not texture_ids.has(sprite.texture):
							texture_ids[sprite.texture] = light.textures.find_key(sprite.texture)
						if sprite.flip_h or sprite.flip_v:return fail("unexpected sprite mirror")
						var pos := Vector2i(sprite.position) - CENTER
						var mode := 2 if sprite.material == light.material else 0
						digest.update(PackedInt32Array([bucket,0,texture_ids[sprite.texture],pos.x,pos.y,
							mode,sprite.self_modulate.a8]).to_byte_array())
				if light.layers.size() != step.layers.size():return fail("layer count in " + key)
				tick += int(step.duration_ticks)
				if slot == 0:
					steps += 1
					layers += step.layers.size()
			if tick != int(light.table.clips[key].duration):return fail("duration in " + key)
	var actual := digest.finish().hex_encode()
	if actual != "fffa4d137d6960d8e780656251505526d2e3fc94bd14fdeb662f32c9df7fee16":
		return fail("actor/slot draw sequence differs from original, SHA-256 " + actual)
	print("EFCT programs ", light.loaded.size(), ", source frames ", light.textures.size(),
		", steps ", steps, ", layer appearances ", layers, ", 6609 body/slot lists matched")
	return [light.table.skills.size(), light.loaded.size(), light.textures.size(), steps, layers] == [612, 143, 1433, 2203, 4209]


func check_pixels(key: String, tick: int, rows: Array) -> bool:
	var archive := FileAccess.open(light.archive, FileAccess.READ)
	archive.seek(8 + 4 * 6)
	var ids := rows.filter(func(row): return row[0] >= 0).map(func(row): return row[0])
	var images := Atlas.load_images(light.archive, ids, archive.get_32())
	if images.size() != ids.size():return fail("missing pixel reference")
	var body_present := rows.any(func(row): return row[0] == -1)
	var front_present := rows.any(func(row): return row[0] == -2)
	if body_present or front_present:
		var character := Atlas.load_tile("res://assets/school_field/3/frame_012.png").get_image()
		images[-1] = character
		images[-2] = character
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
	light.begin_frame()
	field.ordered.clear()
	if body_present:field.ordered.append(unit)
	if front_present:field.ordered.append(front)
	light.append_clip(key, tick, CENTER, unit)
	light.present(low, field._refresh_actor_layers())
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
				return fail("EFCT %s tick %d pixel %d,%d expected %s got %s" % [key,tick,x,y, b.to_html(), a.to_html()])
	print("EFCT ",key," tick ",tick," readback: ",changed," painted pixels")
	return (changed == 0) == rows.is_empty()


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
	field.size = view.size
	view.add_child(field)
	field.feedback.hide()
	field.session = preload("res://sim/school_field_session.gd").new()
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/school_one/catalog.json"))
	field.session.catalog = {"skins":preload("res://sim/school_combat_limits.gd")._source_numbers(catalog.skins), "interaction":{"logic_hz":30, "move_interval":8}}
	field.origin = Vector2(CENTER)-Vector2(16,8)
	front = unit.duplicate()
	front.instance_id = 4
	front.cell = Vector2i(0,1)
	front.from_cell = front.cell
	var data := OS.get_environment("CROSS_HERMIT_DATA")
	if data.is_empty():data = ProjectSettings.globalize_path("res://../CROSS HERMIT/CROSS HERMIT/DATA")
	var ok := light.configure(data) and check_catalog()
	if ok and "--pixels" in OS.get_cmdline_user_args():
		if DisplayServer.get_name() == "headless":ok = fail("--pixels requires a rendered viewport")
		else:
			ok = await check_pixels("3059",42,[[291,-45,-24,2,178],[1197,6,-36,0,255],[146,-9,-43,2,127]])
			if ok:
				# Group 11's opaque figure precedes group 7's overlapping light.
				ok = await check_pixels("3108",22,[[236,-37,-19,2,255],[9,-39,-22,2,51],
					[1038,6,-45,0,255],[10,3,-47,2,51]])
			if ok:ok = await check_pixels("3073",49,[])
			if ok:ok = await check_pixels("2045",0,[[845,-1,-46,2,255],[-1,-20,-55,0,255],[857,-40,-28,2,255]])
			if ok:ok = await check_pixels("2045",0,[[845,-1,-46,2,255],[-1,-20,-55,0,255],[857,-40,-28,2,255],
				[-2,-20,-39,0,255]])
	quit(0 if ok else 1)
