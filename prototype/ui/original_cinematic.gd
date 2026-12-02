extends Control
## Render original scheduler frames, looking up texture pixels in the installed game.
signal finished
const AudioOptions := preload("res://sim/original_audio_options.gd")
const FILMS := {
	"opening":["OP/OPDATA.BIN",96469768,48,16204,"OPENING.MP3"],
	"demo":["OP/DEMODATA.BIN",114819992,57,17822,"OPENING.MP3"],
	"ending":["ED/EDDATA.BIN",7340104,4,23808,"ENDING.MP3"]}
const ARG_COUNTS := [7,4,8,8,12,10,14,8,8,8]
var music := AudioStreamPlayer.new()
var speech := AudioStreamPlayer.new()
var stage := Node2D.new()
var additive := CanvasItemMaterial.new()
var white: Texture2D
var sheets: Dictionary = {}
var textures: Dictionary = {}
var recent: Array[int] = []
var sprites: Array[Sprite2D] = []
var atlas: FileAccess
var animation: FileAccess
var shapes := []
var voices := {}
var data := PackedByteArray()
var frame_count := 0
var frame_index := 0
var frame_base := 0
var last_list := -1
var elapsed := 0.0
var tick := -1
var kind := ""
var source_root := ""

func _ready() -> void:
	AudioOptions.route(music, AudioOptions.MUSIC)
	AudioOptions.route(speech, AudioOptions.VOICE)
	add_child(music)
	add_child(speech)
	add_child(stage)
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var solid := Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
	solid.fill(Color.WHITE)
	white = ImageTexture.create_from_image(solid)
	clip_contents = true
	resized.connect(_fit)
	set_process(false)

func _fit() -> void:
	var ratio := minf(size.x/1024,size.y/768)
	stage.position = (size-Vector2(1024,768)*ratio)/2
	stage.scale = Vector2.ONE*ratio

func _load_sheets() -> bool:
	var film: Array = FILMS[kind]
	atlas = FileAccess.open(source_root.path_join(film[0]),FileAccess.READ)
	if atlas == null or atlas.get_length() != film[1] or atlas.get_32() != film[1] or atlas.get_32() != film[2]: return false
	var offsets := []
	for i in film[2]: offsets.append(atlas.get_32())
	for i in offsets.size():
		atlas.seek(offsets[i])
		if atlas.get_16() != 0x5844 or atlas.get_16() != 2: return false
		var w := atlas.get_16()
		var h := atlas.get_16()
		var stride := atlas.get_16()
		var rows := atlas.get_16()
		if w != stride or w not in [512,1024] or h not in [256,512,768,1024] or h > rows: return false
		sheets[i] = [atlas.get_position(),Vector2i(w,h)]
	if kind == "ending": return true
	animation = FileAccess.open(source_root.path_join("OP/OPDATA2.BIN"),FileAccess.READ)
	if animation == null or animation.get_32() != 456492 or animation.get_32() != 7: return false
	animation.seek(8+6*4)
	var bitmaps := animation.get_32()
	animation.seek(bitmaps+4)
	if animation.get_32() != 53: return false
	offsets.clear()
	for i in 53: offsets.append(bitmaps+animation.get_32())
	for i in offsets.size():
		animation.seek(offsets[i]+18)
		var dims := Vector2i(animation.get_32(),animation.get_32())
		if dims.x <= 0 or dims.x>1024 or dims.y<=0 or dims.y>1024: return false
		sheets[256+i] = [offsets[i],dims]
	return true

func _load_texture(id: int) -> Texture2D:
	if id == -1: return white
	recent.erase(id)
	recent.append(id)
	if textures.has(id): return textures[id]
	var dims: Vector2i = sheets[id][1]
	var image := Image.new()
	if id < 256:
		# Godot's native 16-bit TGA reader accepts the same little-endian A1R5G5B5 pixels.
		var buffer := PackedByteArray()
		buffer.resize(18)
		buffer[2]=2
		buffer.encode_u16(12,dims.x)
		buffer.encode_u16(14,dims.y)
		buffer[16]=16
		buffer[17]=33
		atlas.seek(sheets[id][0])
		buffer.append_array(atlas.get_buffer(dims.x*dims.y*2))
		if image.load_tga_from_buffer(buffer) != OK: return null
		image.adjust_bcs(255.0/248,1.0,1.0)
	else:
		# Original BMPs use palette index zero for transparent pixels.
		animation.seek(int(sheets[id][0])+54)
		var palette := animation.get_buffer(1024)
		var stride := (dims.x+3)&~3
		var indices := animation.get_buffer(stride*dims.y)
		var pixels := PackedByteArray()
		pixels.resize(dims.x*dims.y*4)
		for y in dims.y:
			for x in dims.x:
				var index := int(indices[(dims.y-y-1)*stride+x])
				var dest := (y*dims.x+x)*4
				pixels[dest] = palette[index*4+2]
				pixels[dest+1] = palette[index*4+1]
				pixels[dest+2] = palette[index*4]
				pixels[dest+3] = 255 if index else 0
		image = Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_RGBA8,pixels)
	var texture := ImageTexture.create_from_image(image)
	textures[id] = texture
	if recent.size()>16: textures.erase(recent.pop_front())
	return texture

func _shape(type: int, args: Array) -> Dictionary:
	if type == 0:
		var rgb := Color.hex(((args[5]&0xffffff)<<8)|((args[5]>>24)&255))
		return {"sheet":-1,"rect":Rect2(0,0,1,1),"scale":Vector2(args[2]&65535,args[3]&65535),"shift":Vector2.ZERO,"color":rgb,"add":false}
	var id := int(args[1])
	if not sheets.has(id): return {}
	var rect := Rect2(Vector2.ZERO,Vector2(sheets[id][1]))
	var dest := rect.size
	var shift := Vector2.ZERO
	if type in [2,4,8]:
		rect = Rect2(args[4],args[5],args[6],args[7])
		dest = rect.size
	elif type in [5,6,7]:
		dest = Vector2(args[4],args[5]) if type==7 else Vector2(args[6],args[7])
		var origin := Vector2.ZERO if type==7 else Vector2(args[4],args[5])
		rect = Rect2(origin,Vector2(args[-2],args[-1]))
		shift = -dest/2
	var color := Color.WHITE
	if type in [3,4,6,9]:
		var first := 8 if type in [4,6] else 4
		color = Color(args[first+1]/128.0,args[first+2]/128.0,args[first+3]/128.0,args[first]/255.0)
	return {"sheet":id,"rect":rect,"scale":dest/rect.size if rect.has_area() else Vector2.ZERO,"shift":shift,"color":color,"add":type in [8,9]}

func _load_frames() -> bool:
	var path := "res://data/%s_timeline.gz" % kind
	data = FileAccess.get_file_as_bytes(path).decompress_dynamic(16<<20,FileAccess.COMPRESSION_GZIP)
	if data.size()<20 or data.slice(0,4).get_string_from_ascii() != "ED01": return false
	var count := data.decode_u32(4)
	frame_count = data.decode_u32(8)
	var records := data.decode_u32(12)
	var cursor := 20
	var end := cursor+data.decode_u32(16)
	while cursor<end:
		var index := data.decode_u32(cursor)
		var terminator := data.find(0,cursor+4)
		if terminator < cursor+4 or terminator >= end: return false
		voices[index] = data.slice(cursor+4,terminator).get_string_from_ascii()
		cursor = terminator+1
	for i in count:
		var type := data[cursor]
		cursor += 1
		if type >= ARG_COUNTS.size(): return false
		var args := []
		for j in ARG_COUNTS[type]:
			args.append(data.decode_s32(cursor))
			cursor += 4
		var shape := _shape(type,args)
		if shape.is_empty(): return false
		shapes.append(shape)
	frame_index = cursor
	frame_base = cursor+4*frame_count
	return frame_count == FILMS[kind][3] and cursor == end+records and frame_base<data.size()

func start(root_path: String, film: String) -> bool:
	stop()
	if not FILMS.has(film): return false
	kind = film
	source_root = root_path
	if not _load_sheets() or not _load_frames():
		stop()
		return false
	for path in voices.values():
		if not FileAccess.file_exists(source_root.path_join(path)):
			stop()
			return false
	music.stream = AudioStreamMP3.load_from_file(source_root.path_join("SOUND/BGM/"+FILMS[kind][4]))
	if music.stream == null:
		stop()
		return false
	music.volume_db = 0
	music.play()
	elapsed = 0
	set_process(true)
	_process(0.0)
	return true

func stop() -> void:
	set_process(false)
	for channel in [music,speech]:
		channel.stop()
		channel.stream = null
	for sprite in sprites:
		sprite.texture = null
		sprite.hide()
	data.clear()
	sheets.clear()
	shapes.clear()
	textures.clear()
	recent.clear()
	voices.clear()
	atlas = null
	animation = null
	tick = -1
	last_list = -1

func _process(delta: float) -> void:
	elapsed += delta
	var next := int(elapsed*60)
	if next >= frame_count:
		# 5063A0 requests a 60-tick fade after its last opening frame.
		if kind == "opening" and next < frame_count+60:
			music.volume_db = -50.0*(next-frame_count)/60.0
			if tick != frame_count-1:
				tick = frame_count-1
				_show_tick()
			return
		if kind != "demo":
			stop()
			finished.emit()
			return
		elapsed = fmod(elapsed,frame_count/60.0)
		next = int(elapsed*60)
		music.play(elapsed)
		tick = -1
	if next == tick: return
	for index in voices:
		if tick < index and index <= next:
			speech.stream = AudioStreamMP3.load_from_file(source_root.path_join(voices[index]))
			if speech.stream: speech.play()
	tick = next
	_show_tick()

func _show_tick() -> void:
	var start := frame_base+data.decode_u32(frame_index+4*tick)
	if start==last_list: return
	last_list = start
	var count := data.decode_u16(start)
	while sprites.size()<count:
		var sprite := Sprite2D.new()
		sprite.centered = false
		sprite.region_enabled = true
		sprite.region_filter_clip_enabled = true
		stage.add_child(sprite)
		sprites.append(sprite)
	for i in sprites.size():
		var sprite := sprites[i]
		if i>=count:
			sprite.hide()
			sprite.texture = null
			continue
		var offset := start+2+6*i
		var shape: Dictionary = shapes[data.decode_u16(offset)]
		sprite.texture = _load_texture(shape.sheet)
		sprite.material = additive if shape.add else null
		sprite.region_rect = shape.rect
		sprite.scale = shape.scale
		sprite.self_modulate = shape.color
		sprite.position = Vector2(data.decode_s16(offset+2),data.decode_s16(offset+4))+shape.shift
		sprite.show()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
