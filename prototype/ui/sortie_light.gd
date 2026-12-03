extends Node2D
## EFCT sprites are decoded once per used program from the original archive.
const Atlas := preload("res://ui/original_ui_atlas.gd")
const Anim := preload("res://sim/anim_timeline.gd")
var archive: String
var table: Dictionary
var textures: Dictionary={}
var loaded: Dictionary={}
var layers: Array=[]
var owners: Dictionary = {}
var active_parents: Dictionary = {}


func _ready() -> void:
	visibility_changed.connect(_update_light_visibility)


func _update_light_visibility() -> void:
	for parent: Node2D in active_parents:
		if parent != self:parent.visible = visible


func begin_frame() -> void:
	layers.clear()
	owners.clear()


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


func append_clip(key:String, age:int, feet:Vector2, unit:Dictionary, slot := 0) -> void:
	if not table.clips.has(key):return
	var picked:=Anim.step_at(table.clips[key],age)
	if picked.is_empty() or not _load_clip(key):return
	var id: int = unit.instance_id
	if not owners.has(id):owners[id] = {"unit":unit, "slots":[[],[],[],[],[]]}
	var work := []
	for priority in picked.step.work:work.append([int(priority), []])
	owners[id].slots[slot].append([age, work])
	for layer in picked.step.layers:
		var texture:Texture2D=textures[int(layer[0])]
		var position_in_field := Vector2(layer[1],layer[2])
		if layer[3]:
			position_in_field.x = -position_in_field.x - texture.get_width()
		if layer[4]:
			position_in_field.y = -position_in_field.y - texture.get_height()
		var drawn := [int(layer[5]), layers.size(), texture, position_in_field + feet,
			bool(layer[3]), bool(layer[4]), int(layer[6]), int(layer[7])]
		layers.append(drawn)
		work[int(layer[8])][1].append(drawn)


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
	begin_frame()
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
				(field.origin+s.position(target)).floor() + event.get("offset",Vector2.ZERO),target)
		for impact in s.sync_effects.arrow_targets:
			var target: Dictionary = s.find_unit(impact.id)
			if not target.is_empty() and s.inside(target.cell) and field.visible_cells[target.cell.y*s.field_width+target.cell.x]!=0:
				append_clip(str(int(table.skills[str(impact.skill)][3])),clock-impact.start,
					(field.origin+s.position(target)).floor()+impact.offset,target)
		for impact in s.sync_effects.storm_targets:
			var target: Dictionary = s.find_unit(impact.id)
			if target in visible_units:
				append_clip("3073", clock-impact.start, (field.origin+s.position(target)).floor()+impact.offset,target)
		for effect in s.sync_effects.instances:
			var key := str(int(table.skills[str(effect.skill)][2]))
			var age: int = clock - effect.start
			if age < 0 or age >= table.clips[key].duration:continue
			var caster: Dictionary = s.find_unit(effect.caster)
			if caster.is_empty():continue
			var world: Vector2 = s.position(caster) + effect.offset
			var cell := Vector2i(floori(world.x/32), floori(world.y/16))
			if s.inside(cell) and field.visible_cells[cell.y*s.field_width+cell.x]!=0:
				append_clip(key, age, (field.origin+world).floor(),caster)
		for impact in s.healing_visuals:
			var key:=str(int(table.heals[str(impact.skill)]))
			var age:int=clock-impact.start
			if age<0 or age>=table.clips[key].duration:continue
			var recipient:Dictionary=s.find_unit(impact.id)
			if recipient in visible_units:
				append_clip(key,age,(field.origin+s.position(recipient)).floor()+impact.offset,recipient)
		for impact in s.pending_wards:
			var recipient:Dictionary=s.find_unit(impact.id)
			if recipient in visible_units:
				append_clip(str(impact.program),clock-impact.start,(field.origin+s.position(recipient)).floor()+impact.offset,recipient)
		for recipient:Dictionary in visible_units:
			var ward := active_ward(recipient, clock)
			if not ward.is_empty():
				append_clip(str(int(table.wards[ward])), clock - int(recipient[ward + "_started"]),
					(field.origin+s.position(recipient)).floor(),recipient,4)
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
			append_clip(key,now-int(cast.release if released else cast.start),(field.origin+s.position(unit)).floor(),
				unit,0 if released else 1)
	present(field.low_light, field._refresh_actor_layers())


# 46CBD0 submits the character work followed by the five attachment slots.
# 40B890 exchanges list entries on strictly lower priority, including blank work.
func present(below_actors: Node2D, actor_hosts: Dictionary) -> void:
	var counts := {}
	for id in actor_hosts:
		if not owners.has(id):continue
		var actor: Node2D = actor_hosts[id]
		var work := [[7, null]]
		for clips: Array in owners[id].slots:
			work.append([0, []])
			clips.sort_custom(func(a,b): return a[0] < b[0])
			for clip in clips:work.append_array(clip[1])
		for i in work.size():
			for j in range(i+1,work.size()):
				if work[j][0] < work[i][0]:
					var swap: Array = work[i]
					work[i] = work[j]
					work[j] = swap
		var foot := actor.get_child(0) as Node2D
		for item: Array in work:
			if item[1] == null:
				foot = actor.get_child(1) as Node2D
				continue
			for layer: Array in item[1]:
				var parent := below_actors if layer[0] == 0 else self if layer[0] >= 13 else foot
				var index: int = counts.get(parent, 0)
				_show_sprite(parent, index, layer)
				counts[parent] = index + 1
	for parent: Node2D in active_parents:
		for index in range(counts.get(parent,0), parent.get_child_count()):
			(parent.get_child(index) as Sprite2D).hide()
	active_parents = counts
	_update_light_visibility()


static func add_foot_layers(actor: Node2D) -> void:
	var behind := Node2D.new()
	behind.show_behind_parent = true
	actor.add_child(behind)
	actor.add_child(Node2D.new())


func _show_sprite(parent: Node2D, index: int, layer: Array) -> void:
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
