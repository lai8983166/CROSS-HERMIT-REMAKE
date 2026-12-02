extends Control
## Source artwork and pointer positions share the native 1024 × 768 canvas.
const Atlas := preload("res://ui/original_ui_atlas.gd")
const CANVAS := Rect2(0,0,1024,768)
static var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player_adv_layout.json"))
var data_root := ""
var font := SystemFont.new()
var pointer := Vector2(-1,-1)
var textures := {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_mode = Control.FOCUS_ALL
	font.font_names = PackedStringArray(["MingLiU","PMingLiU","Microsoft JhengHei","Noto Serif CJK TC"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	pointer = logical_point(get_local_mouse_position())
	mouse_exited.connect(func(): pointer = Vector2(-1,-1); queue_redraw())
	grab_focus()


func logical_point(local: Vector2) -> Vector2:
	var factor := minf(size.x / CANVAS.size.x,size.y / CANVAS.size.y)
	if factor <= 0: return Vector2(-1,-1)
	return ((local - (size - CANVAS.size * factor) / 2.0) / factor).floor()


func begin_drawing() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
	var factor := minf(size.x / CANVAS.size.x,size.y / CANVAS.size.y)
	draw_set_transform((size - CANVAS.size * factor) / 2.0,0,Vector2.ONE * factor)


func adv_texture(filename: String) -> Texture2D:
	if filename.is_empty(): return null
	if not textures.has(filename):
		var images := Atlas.load_images(data_root.path_join("ADV/BIN/" + filename),[0])
		textures[filename] = ImageTexture.create_from_image(images[0]) if images.has(0) else null
	return textures[filename]


func draw_background(id: int, tint := Color.WHITE) -> void:
	var texture := adv_texture(layout.backgrounds.get(str(id),""))
	if texture: draw_texture(texture,Vector2.ZERO,tint)


func draw_piece(texture: Texture2D, position_: Vector2, region: Rect2, tint := Color.WHITE) -> void:
	if texture:
		draw_texture_rect_region(texture,Rect2(position_,region.size),region,tint)


func write_text(where: Vector2, line: String, font_size: int, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, tint := Color.WHITE) -> void:
	draw_string(font,where + Vector2(2,2),line,align,width,font_size,Color(0.03,0.03,0.03,tint.a))
	draw_string(font,where,line,align,width,font_size,tint)
