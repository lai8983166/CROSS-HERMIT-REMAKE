extends Control
## Opening phase zero of 0x5063A0, drawn from the original 1024-wide OP atlas.
signal finished
const AudioOptions := preload("res://sim/original_audio_options.gd")
const LAYERS := [
	[Vector2(434,325), Rect2i(479,425,161,102), 29, 189],
	[Vector2(443,424), Rect2i(804,142,118,26), 59, 165],
	[Vector2(443,443), Rect2i(678,142,126,26), 63, 169],
]
const FADE_IN := [
	[0,13,23,36,46,59,69,82,92,105,115,128,143,153,166,176,189,199,212,222,235,245,255],
	[0,18,31,46,64,74,92,105,120,138,153,166,184,194,212,227,240,255],
	[0,18,31,46,64,74,92,105,120,138,153,166,184,194,212,227,240,255],
]
const FADE_OUT := [
	[255,250,245,240,235,227,222,212,207,199,194,189,184,176,171,161,156,148,143,138,133,133,125,120,115,105,97,92,87,82,74,69,59,54,46,41,36,31,23,18,8,0],
	[255,245,235,222,212,199,189,176,166,153,143,133,120,110,97,87,74,64,51,41,26,18,0],
	[255,245,235,222,207,194,184,171,156,143,133,120,105,92,82,69,41,31,18,0],
]
var layers: Array[Texture2D] = []
var music := AudioStreamPlayer.new()
var elapsed := 0.0


func _ready() -> void:
	AudioOptions.route(music, AudioOptions.MUSIC)
	add_child(music)
	set_process(false)


func start(root: String) -> bool:
	stop()
	var file := FileAccess.open(root.path_join("OP/OPDATA.BIN"), FileAccess.READ)
	if file == null or file.get_length() != 96469768:
		return false
	file.seek(200)
	if file.get_buffer(12).hex_encode() != "445802000004000400040004":
		return false
	for layer in LAYERS:
		var rect: Rect2i = layer[1]
		var pixels := PackedByteArray()
		pixels.resize(rect.size.x * rect.size.y * 4)
		for y in rect.size.y:
			file.seek(212 + 2 * ((rect.position.y+y)*1024 + rect.position.x))
			var row := file.get_buffer(rect.size.x * 2)
			for x in rect.size.x:
				var color := row.decode_u16(x*2)
				var dest := 4*(y*rect.size.x+x)
				for channel in 3:
					var value := (color >> (10-5*channel)) & 31
					pixels[dest+channel] = (value << 3) | (value >> 2)
				pixels[dest+3] = 255 if color & 32768 else 0
		layers.append(ImageTexture.create_from_image(Image.create_from_data(rect.size.x,rect.size.y,false,Image.FORMAT_RGBA8,pixels)))
	var soundtrack := root.path_join("SOUND/BGM/OPENING.MP3")
	if not FileAccess.file_exists(soundtrack):
		stop()
		return false
	music.stream = AudioStreamMP3.load_from_file(soundtrack)
	if music.stream == null or music.stream.get_length() <= 0:
		stop()
		return false
	elapsed = 0
	music.play()
	set_process(true)
	queue_redraw()
	return true


func stop() -> void:
	set_process(false)
	music.stop()
	music.stream = null
	layers.clear()
	queue_redraw()


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed*60 >= 272:
		stop()
		finished.emit()
	else:
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
	var scale_factor := minf(size.x/1024.0,size.y/768.0)
	draw_set_transform((size-Vector2(1024,768)*scale_factor)/2,0,Vector2.ONE*scale_factor)
	var tick := int(elapsed*60)
	for index in layers.size():
		var start_tick: int = LAYERS[index][2]
		var end_tick: int = LAYERS[index][3]
		if tick < start_tick:
			continue
		var alpha: int
		if tick >= end_tick:
			var step := maxi(0, (tick-end_tick-1)>>1)
			alpha = FADE_OUT[index][mini(step,FADE_OUT[index].size()-1)]
		else:
			var step := maxi(0, (tick-start_tick-1)>>1)
			alpha = FADE_IN[index][mini(step,FADE_IN[index].size()-1)]
		draw_texture(layers[index],LAYERS[index][0],Color(1,1,1,alpha/255.0))
