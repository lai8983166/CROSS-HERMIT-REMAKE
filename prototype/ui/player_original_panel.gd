extends "res://ui/player_adv_canvas.gd"
var sheets := {}
var cursor: Texture2D

func _ready() -> void:
	super()
	var images := Atlas.load_images(data_root.path_join("SLPROG/SLPROG.BIN"),[0])
	if images.has(0):
		cursor = ImageTexture.create_from_image(images[0].get_region(Rect2i(0,0,40,40)))
		Atlas.use_software_cursor(self)

func read_sheets(path: String, indices: Array) -> Dictionary:
	var images := Atlas.load_images(data_root.path_join(path),indices)
	for i in images: sheets[i] = ImageTexture.create_from_image(images[i])
	return images

func sprite(sheet: int, x: int, y: int, w: int, h: int, u := 0, v := 0) -> void:
	if sheets.has(sheet): draw_texture_rect_region(sheets[sheet],Rect2(x,y,w,h),Rect2(u,v,w,h))

func caption(x: int,y: int,text: String, pixels := 15, width := -1, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font,Vector2(x,y),text,align,width,pixels,Color.WHITE)

func _input_pointer(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer = logical_point(event.position)
		queue_redraw()

func draw_pointer() -> void:
	if cursor and CANVAS.has_point(pointer):
		draw_texture(cursor,pointer.floor())

