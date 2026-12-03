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
		if file == null:return false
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
		var position_in_field := Vector2(layer[1],layer[2])
		if layer[3]:
			position_in_field.x = -position_in_field.x - texture.get_width()
		if layer[4]:
			position_in_field.y = -position_in_field.y - texture.get_height()
		layers.append([int(layer[5]), layers.size(), texture, position_in_field + feet,
			bool(layer[3]), bool(layer[4]), int(layer[6]), int(layer[7])])


func hit_program(event: Dictionary) -> int:
	if event.get("effect_already_started",false):return 0
	if event.has("direct_skill"):
		return int(table.skills[str(event.direct_skill)][3])
	var variants: Array = table.hits.get(str(event.get("weapon_attack",event.attack)), [])
	if event.reaction == 0 or variants.is_empty():
		return 0
	var index := 0 if event.reaction == 4 else 2 if event.reaction == 3 else 1
	var base := int(variants[index])
	if event.has("variant") and base in [2001,2007,2012,2018,2023,2029,2052,2057]:
		return base + int(event.variant)
	return base


static func active_ward(unit: Dictionary, clock: int) -> String:
	if unit.has("magic_ward_started") and unit.get("magic_ward_until",0) > clock:return "magic_ward"
	if unit.has("barrier_started") and unit.get("barrier_until",0) > clock:return "barrier"
	return ""


func refresh(field, visible_units:Array) -> void:
	layers.clear()
	var s=field.session
	if s.has_method("cast_width"):
		var clock:int=s.elapsed+field.animation_clock()%2
		for event in s.combat_feedback:
			var program := hit_program(event)
			if program == 0:continue
			var target:Dictionary=s.find_unit(event.target)
			if target.is_empty() or not s.inside(target.cell):continue
			if field.visible_cells[target.cell.y*s.field_width+target.cell.x]==0:continue
			append_clip(str(program),field.animation_clock()-2*event.frame,
				(field.origin+s.position(target)).floor() + event.get("offset",Vector2.ZERO))
		for impact in s.sync_effects.arrow_targets:
			var target: Dictionary = s.find_unit(impact.id)
			if not target.is_empty() and s.inside(target.cell) and field.visible_cells[target.cell.y*s.field_width+target.cell.x]!=0:
				append_clip(str(int(table.skills[str(impact.skill)][3])),clock-impact.start,
					(field.origin+s.position(target)).floor()+impact.offset)
		for impact in s.sync_effects.storm_targets:
			var target: Dictionary = s.find_unit(impact.id)
			if target in visible_units:
				append_clip("3073", clock-impact.start, (field.origin+s.position(target)).floor()+impact.offset)
		for effect in s.sync_effects.instances:
			var key := str(int(table.skills[str(effect.skill)][2]))
			var age: int = clock - effect.start
			if age < 0 or age >= table.clips[key].duration:continue
			var caster: Dictionary = s.find_unit(effect.caster)
			if caster.is_empty():continue
			var world: Vector2 = s.position(caster) + effect.offset
			var cell := Vector2i(floori(world.x/32), floori(world.y/16))
			if s.inside(cell) and field.visible_cells[cell.y*s.field_width+cell.x]!=0:
				append_clip(key, age, (field.origin+world).floor())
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
				append_clip(str(impact.program),clock-impact.start,(field.origin+s.position(recipient)).floor()+impact.offset)
		for recipient:Dictionary in visible_units:
			var ward := active_ward(recipient, clock)
			if not ward.is_empty():
				append_clip(str(int(table.wards[ward])), clock - int(recipient[ward + "_started"]),
					(field.origin+s.position(recipient)).floor())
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
	present(field.low_light)


# 40B0F0 uses a single foot-depth bucket for groups 1..12.
# Group 0 goes below it and groups 13+ go above it.
static func _draw_bucket(group: int) -> int:
	return 0 if group == 0 else 2 if group >= 13 else 1


func present(below_actors: Node2D) -> void:
	layers.sort_custom(func(a,b):
		var a_bucket := _draw_bucket(a[0])
		var b_bucket := _draw_bucket(b[0])
		return a[1] < b[1] if a_bucket == b_bucket else a_bucket < b_bucket)
	var lower_count := 0
	var upper_count := 0
	for layer in layers:
		var below: bool = layer[0] < 7
		var parent := below_actors if below else self
		var index := lower_count if below else upper_count
		var sprite: Sprite2D
		if index == parent.get_child_count():
			sprite = Sprite2D.new()
			sprite.centered = false
			parent.add_child(sprite)
		else:
			sprite = parent.get_child(index) as Sprite2D
		sprite.texture = layer[2]
		sprite.position = layer[3]
		sprite.flip_h = layer[4]
		sprite.flip_v = layer[5]
		sprite.material = material if layer[6] == 2 else null
		sprite.self_modulate = Color(1, 1, 1, layer[7] / 255.0)
		sprite.show()
		if below:lower_count += 1
		else:upper_count += 1
	for index in range(lower_count, below_actors.get_child_count()):
		(below_actors.get_child(index) as Sprite2D).hide()
	for index in range(upper_count, get_child_count()):
		(get_child(index) as Sprite2D).hide()
