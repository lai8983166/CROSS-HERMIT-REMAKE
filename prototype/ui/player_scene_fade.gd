extends Control
## One outgoing frame survives the screen swap. Never retain the old session.
const STEPS:=32
var previous:ImageTexture
var clock:=0.0
var outgoing:=false
var painted:=false


func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	z_index=4000
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	finish()


func begin(source:String, destination:String) -> void:
	finish()
	if DisplayServer.get_name()=="headless":return
	var route:=source+">"+destination
	if route not in ["title>load","load>school","school>sortie"]:return
	# Title already fades out while its music stops.
	outgoing=source!="title"
	if outgoing:
		var image:=get_viewport().get_texture().get_image()
		if image.is_empty():return
		previous=ImageTexture.create_from_image(image)
	clock=0
	painted=false
	show()
	set_process(true)
	queue_redraw()


func finish() -> void:
	hide()
	set_process(false)
	previous=null
	queue_redraw()


func _input(event:InputEvent) -> void:
	if visible and (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
		finish()


func _process(delta:float) -> void:
	if not painted:return
	clock+=delta*60.0
	if outgoing and clock>=STEPS:
		clock-=STEPS
		outgoing=false
		previous=null
	if clock>=STEPS:finish()
	else:queue_redraw()


func _draw() -> void:
	painted=true
	var rect:=Rect2(Vector2.ZERO,size)
	var amount:=minf(1.0,floorf(clock)*8.0/255.0)
	if outgoing and previous:
		draw_texture_rect(previous,rect,false)
	draw_rect(rect,Color(0,0,0,amount if outgoing else 1.0-amount))
