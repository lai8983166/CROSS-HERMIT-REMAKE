extends RefCounted
## Original UI bundles contain DX A1R5G5B5 textures and indexed Windows bitmaps.
static var colors := PackedInt32Array()
static var transparent_cursor: ImageTexture
static var cursor_users := 0


static func use_software_cursor(control: Control) -> void:
	# Only controls drawing an original cursor use this otherwise unused cursor shape.
	control.mouse_default_cursor_shape = Control.CURSOR_HELP
	if control.tree_exiting.is_connected(_release_cursor):
		return
	control.tree_entered.connect(_acquire_cursor)
	control.tree_exiting.connect(_release_cursor)
	if control.is_inside_tree():
		_acquire_cursor()


static func _acquire_cursor() -> void:
	cursor_users += 1
	if transparent_cursor == null:
		var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		transparent_cursor = ImageTexture.create_from_image(image)
		Input.set_custom_mouse_cursor(transparent_cursor, Input.CURSOR_HELP)


static func _release_cursor() -> void:
	cursor_users -= 1
	if cursor_users == 0:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_HELP)
		transparent_cursor = null


static func load_tile(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var resource := load(path) as Texture2D
		if resource != null:
			return resource
	# Headless source checkouts can run before the editor imports the texture.
	if FileAccess.file_exists(path):
		var image := Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			return ImageTexture.create_from_image(image)
	return null


static func _prepare_colors() -> void:
	if not colors.is_empty():
		return
	colors.resize(65536)
	for value in colors.size():
		var r := (value >> 10) & 31
		var g := (value >> 5) & 31
		var b := value & 31
		r = (r << 3) | (r >> 2)
		g = (g << 3) | (g >> 2)
		b = (b << 3) | (b >> 2)
		colors[value] = r | (g << 8) | (b << 16) | (0xff000000 if value & 32768 else 0)


static func _dx(data: PackedByteArray) -> Image:
	var width := data.decode_u16(4)
	var height := data.decode_u16(6)
	var stride := data.decode_u16(8)
	var rows := data.decode_u16(10)
	if data.decode_u16(2) != 2 or width == 0 or height == 0 or width > stride or height > rows:
		return null
	if 12 + stride * rows * 2 > data.size():
		return null
	var pixels := PackedInt32Array()
	pixels.resize(width * height)
	for y in height:
		var start := 12 + y * stride * 2
		var dest := y * width
		for x in width:
			pixels[dest + x] = colors[data.decode_u16(start + x * 2)]
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels.to_byte_array())


static func _bmp(data: PackedByteArray) -> Image:
	if data.size() < 54 or data.decode_u32(14) != 40 or data.decode_u16(28) != 8 or data.decode_u32(30) != 0:
		return null
	var start := data.decode_u32(10)
	var width := data.decode_s32(18)
	var height := data.decode_s32(22)
	var stride := (width + 3) & ~3
	if width <= 0 or height <= 0 or start < 58 or start > 1078 or start + stride * height > data.size():
		return null
	var palette := PackedInt32Array()
	palette.resize(256)
	for i in range(1, (start - 54) >> 2):
		var red := data[56 + i * 4] >> 3
		var green := data[55 + i * 4] >> 3
		var blue := data[54 + i * 4] >> 3
		palette[i] = colors[32768 | (red << 10) | (green << 5) | blue]
	var pixels := PackedInt32Array()
	pixels.resize(width * height)
	for y in height:
		var row := start + (height - 1 - y) * stride
		var dest := y * width
		for x in width:
			pixels[dest + x] = palette[data[row + x]]
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels.to_byte_array())


static func load_images(path: String, ids: Array, section_offset := 0) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or section_offset < 0 or section_offset + 12 > file.get_length():
		return {}
	file.seek(section_offset)
	var length_limit := file.get_32()
	if length_limit < 12 or section_offset + length_limit != file.get_length():
		return {}
	var count := file.get_32()
	if count <= 0 or 8 + 4 * count > length_limit:
		return {}
	var offsets := PackedInt64Array()
	for i in count:
		offsets.append(file.get_32())
	offsets.append(length_limit)
	_prepare_colors()
	var result := {}
	for id: int in ids:
		if id < 0 or id >= count or offsets[id] < 8 + count * 4:
			return {}
		var length := offsets[id + 1] - offsets[id]
		if length < 12 or offsets[id + 1] > length_limit:
			return {}
		file.seek(section_offset+offsets[id])
		var data := file.get_buffer(length)
		var sheet: Image
		match data.decode_u16(0):
			0x5844: sheet = _dx(data)
			0x4d42: sheet = _bmp(data)
		if sheet == null:
			return {}
		result[id] = sheet
	return result
