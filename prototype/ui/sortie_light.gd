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
		var clock:int=s.elapsed+field.animation_clock()%2
		for event in s.combat_feedback:
			var reaction:int=event.get("reaction",0)
			var key:=str(event.get("attack",0))
			if reaction==0 or not table.hits.has(key):continue
			var target:Dictionary=s.find_unit(event.target)
			if target.is_empty() or not s.inside(target.cell):continue
			if field.visible_cells[target.cell.y*s.field_width+target.cell.x]==0:continue
			var index:=0 if reaction==4 else 2 if reaction==3 else 1
			var clip:=str(int(table.hits[key][index]))
			append_clip(clip,field.animation_clock()-2*event.frame,(field.origin+s.position(target)).floor())
		for impact in s.healing_visuals:
			var key:=str(int(table.heals[str(impact.skill)]))
			var age:int=clock-impact.start
			if age<0 or age>=table.clips[key].duration:continue
			var recipient:Dictionary=s.find_unit(impact.id)
			if recipient in visible_units:
				append_clip(key,age,(field.origin+s.position(recipient)).floor()+impact.offset)
		for impact in s.pending_wards:
			var recipient:Dictionary=s.find_unit(impact.id)
			if recipient in visible_units:
				append_clip("3069",clock-impact.start,(field.origin+s.position(recipient)).floor()+impact.offset)
		for recipient:Dictionary in visible_units:
			if recipient.has("barrier_started") and recipient.get("barrier_until",0)>clock:
				append_clip("1030",clock-recipient.barrier_started,(field.origin+s.position(recipient)).floor())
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
	paint(self,false)


func paint(canvas:CanvasItem, below:bool) -> void:
	for layer in layers:
		if (layer[0]<7)==below:canvas.draw_texture_rect(layer[1],layer[2],false)
