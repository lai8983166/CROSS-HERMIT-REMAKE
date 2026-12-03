extends Node2D
## EFCT sprites are decoded once per used program from the original archive.
const Atlas := preload("res://ui/original_ui_atlas.gd")
const Anim := preload("res://sim/anim_timeline.gd")
var archive: String
var table: Dictionary
var textures: Dictionary={}
var loaded: Dictionary={}
var layers: Array=[]


func configure(root: String) -> bool:
	archive=root.path_join("DXANIM/EFCT.BIN")
	table=JSON.parse_string(FileAccess.get_file_as_string("res://data/sortie_light.json"))
	var blend:=CanvasItemMaterial.new()
	blend.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	material=blend
	return table.has("clips") and table.has("skills")


func _load_clip(key:String) -> bool:
	if loaded.has(key):return true
	var ids: Array=[]
	for step in table.clips[key].steps:
		for layer in step.layers:
			var id:=int(layer[0])
			if not textures.has(id) and id not in ids:ids.append(id)
	if not ids.is_empty():
		var file:=FileAccess.open(archive,FileAccess.READ)
		file.seek(8+6*4)
		var images:=Atlas.load_images(archive,ids,file.get_32())
		if images.size()!=ids.size():return false
		for id in ids:textures[id]=ImageTexture.create_from_image(images[id])
	loaded[key]=true
	return true


func append_clip(key:String, age:int, feet:Vector2) -> void:
	if not table.clips.has(key):return
	var picked:=Anim.step_at(table.clips[key],age)
	if picked.is_empty() or not _load_clip(key):return
	for layer in picked.step.layers:
		var texture:Texture2D=textures[int(layer[0])]
		var rect:=Rect2(Vector2(layer[1],layer[2]),texture.get_size())
		if layer[3]:
			rect.position.x=-rect.end.x
			rect.size.x=-rect.size.x
		if layer[4]:
			rect.position.y=-rect.end.y
			rect.size.y=-rect.size.y
		rect.position+=feet
		layers.append([int(layer[5]),texture,rect])


func refresh(field, visible_units:Array) -> void:
	layers.clear()
	var s=field.session
	if s.has_method("cast_width"):
		var casts:Array=[s.field_spell,s.healing_spell]
		casts.append_array(s.other_field_casts.values())
		for id in s.aimed_skills:
			var aimed:Dictionary=s.aimed_skills[id].duplicate()
			aimed.caster=id
			casts.append(aimed)
		for cast in casts:
			if not cast.has("start") or not table.skills.has(str(cast.skill)):continue
			var unit:Dictionary=s.find_unit(cast.caster)
			if unit not in visible_units:continue
			var now:int=s.elapsed+field.animation_clock()%2
			var released:bool=now>=cast.release
			var key:=str(int(table.skills[str(cast.skill)][int(released)]))
			append_clip(key,now-int(cast.release if released else cast.start),(field.origin+s.position(unit)).floor())
	layers.sort_custom(func(a,b):return a[0]<b[0])
	queue_redraw()


func _draw() -> void:
	for layer in layers:draw_texture_rect(layer[1],layer[2],false)
