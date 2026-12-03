extends "res://ui/school_field_trial.gd".FieldCanvas
## Field coordinates exclude the 30-pixel header and use the original 32×16 cell.
const Atlas := preload("res://ui/original_ui_atlas.gd")
const Anim := preload("res://sim/anim_timeline.gd")
const Flinch := preload("res://ui/sortie_flinch.gd")
static var patrol_draws: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/map02_attack_draws.json"))
var flinch:=Flinch.new()
var sentry:=preload("res://ui/sortie_sentry.gd").new()
var seen := PackedByteArray()
var visible_cells := PackedByteArray()
var observers := []
var miniature: ImageTexture
var light:=preload("res://ui/sortie_light.gd").new()
var low_light:=Node2D.new()
var wall_material := CanvasItemMaterial.new()
var actors:=Node2D.new()
var feedback:=Node2D.new()
var ordered:Array=[]
var paint_units: Array = []
var combat_sheet: Texture2D
var show_selection := false
var selection_ids: Array[int] = []
var skill_reach := -1

# 43C1D0 reads the radius entries in the first section of the shared MAPCOM.
static var range_masks: Array[PackedByteArray] = []


static func load_masks(root: String) -> bool:
	if range_masks.size() == 33: return true
	var path := root.path_join("TACTICS/MAPCOM.BIN")
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/school_map_common_rules.json"))
	if FileAccess.get_sha256(path) != rules.map_common_source.sha256: return false
	var raw := FileAccess.get_file_as_bytes(path)
	for row in rules.first_section_entries:
		var radius: int = row.index
		var offset: int = row.file_offset
		var side := 2*radius+1
		range_masks.append(raw.slice(offset,offset+side*side))
	return range_masks.size() == 33


# The constructor copies 615EAC[role*2] to work+502. 46FD70 indexes
# the signed x/y offset and half extents at 615E5C with that byte.
static var hit_shapes := "00e6121a00ea182000de282400f8121200c2164800f2181800e80c2800f0121600e0162400e01e2400dd102400bc4440d0d4323724d42b2a0cc22a2ce4b8505820ce3e3e00c24830fcef201e0ce21626".hex_decode()
static var hit_indices := ("02030303030303010101010303030307070707000000000000000000000000000000000000000000000000000000000000000008080808" +
	"03030303020202020202020200000000020202020202000000000000000000000404040404040505050505050404040404040505000000" +
	"000606060607070707090909090a0a0a0a0a0a0a0a000000000000000000000b0d0c0e0f1011001213000000000000000000000000000000").hex_decode()
const MARKER_FRAMES := 8
const MARKER_TICKS := 5
const GROUND_FIRST_IMAGE := 1522
const GROUND_IMAGES := 5
const GROUND_FRAME_TICKS := 6
const GROUND_TOTAL_TICKS := 36
var ground_center := Vector2i(-1,-1)
var ground_frame := -1
var ground_started := -1
static var ground_frames: Array[Texture2D] = []
static var ground_offsets: Array[Vector2] = []
static var selection_frames: Array[Texture2D] = []
static var selection_offsets: Array[Vector2] = []


static func load_selection_frames(root: String) -> bool:
	Flinch.root=root
	if not selection_frames.is_empty(): return true
	var path := root.path_join("DXANIM/EFCT.BIN")
	if FileAccess.get_sha256(path) != "9c0a8896610e8168f324bc0ca91bc7e860024a8e54cf713db8ad33c2f8906106": return false
	var file := FileAccess.open(path,FileAccess.READ)
	file.seek(8+5*4)
	var rectangles := file.get_32()
	var bitmaps := file.get_32()
	# 466212 selects block 1, program 0x41; its eight layers share (0,-55).
	var ids := range(632,632+MARKER_FRAMES)+range(GROUND_FIRST_IMAGE,GROUND_FIRST_IMAGE+GROUND_IMAGES)
	var images := Atlas.load_images(path,ids,bitmaps)
	if images.size() != ids.size(): return false
	for id in ids:
		file.seek(rectangles+8*id)
		var rect := file.get_buffer(8)
		var offset:=Vector2(rect.decode_s16(4)-rect.decode_s16(0)/2,rect.decode_s16(6)-rect.decode_s16(2)/2)
		var sprite:=ImageTexture.create_from_image(images[id])
		if id>=GROUND_FIRST_IMAGE:
			# EFCT 1:58 has five visible descriptors at (-4,-12), then an empty one.
			ground_offsets.append(offset+Vector2(-4,-12))
			ground_frames.append(sprite)
		else:
			selection_offsets.append(offset+Vector2(0,-55))
			selection_frames.append(sprite)
	return true


func animation_clock() -> int:
	return session.frame*2+int(session._accumulator*float(session.catalog.interaction.logic_hz)+1e-8>=0.5)


func selection_frame() -> int:
	return (animation_clock()/MARKER_TICKS)%MARKER_FRAMES


func start_ground_feedback(cell: Vector2i) -> void:
	ground_center=cell*Vector2i(32,16)+Vector2i(16,8)
	ground_started=animation_clock()
	ground_frame=0
	queue_redraw()


func clear_ground_feedback() -> void:
	ground_center=Vector2i(-1,-1)
	ground_started=-1
	ground_frame=-1


func advance_ground_feedback() -> void:
	if ground_started<0:return
	var age:=animation_clock()-ground_started
	if age>=GROUND_TOTAL_TICKS:
		clear_ground_feedback()
	else:
		ground_frame=age/GROUND_FRAME_TICKS if age<GROUND_IMAGES*GROUND_FRAME_TICKS else -1


static func skin_overrides_for(next) -> Variant:
	if next.get("scene_id")!=22:return {}
	var raw:=FileAccess.get_file_as_string("res://assets/school_twenty_two_actions/catalog.json").replace("\r\n","\n")
	if raw.sha256_text()!="cf4a75758957a53121500e14428f96a4883b6f61228f86f4891ab6c721f67e20":return null
	var delta: Dictionary=preload("res://sim/school_combat_limits.gd")._source_numbers(JSON.parse_string(raw))
	var result:={}
	for key in delta:
		var skin: Dictionary=next.catalog.skins[key].duplicate(true)
		skin.actions.merge(delta[key].actions)
		skin.frames.merge(delta[key].frames)
		result[key]=skin
	return result


# The field catalogs exported screen-up under keypad 2. The unit controller
# uses keypad 8 for north, 2 for south, 4 for west and 6 for east.
static func pose_slot(unit: Dictionary, facing: String) -> String:
	if unit.character_id in range(387,407) or unit.character_id in range(411,415):
		# 46C040/46C290: side zero's 618568 relationship row maps to raw
		# keypad 3, 6, 9, 2. These are already catalog slots, not walk vectors.
		return ["NE","E","SE","N","NE","E","SE","N","E","E","E","E","E","E","E","E"][unit.side]
	return preload("res://sim/sortie_sync_effects.gd").WALKER_SLOT[facing]


static func pose_step(pose: Dictionary, action: String, ticks: int) -> Dictionary:
	if action in ["basic_recover","flinch"] and pose.loop_from == null and ticks >= 0:
		# 46B760 updates the newly selected action before the world is drawn.
		# The main DxAnim owner keeps its displayed descriptor after completion.
		return Anim.step_at(pose,mini(ticks+1,Anim.total_ticks(pose)-1))
	return Anim.step_at(pose,ticks,true)


func draw_unit_pose(canvas: CanvasItem, unit: Dictionary, ground: Vector2,
		action: String, facing: String, ticks: int, wall_light := false) -> void:
	var skin: Dictionary = skin_overrides.get(unit.skin_key,session.catalog.skins[unit.skin_key])
	var pose: Dictionary = skin.actions[action][pose_slot(unit,facing)]
	_draw_pose(canvas,ground,skin,pose,action,ticks,wall_light)


func patrol_attack_start(unit: Dictionary) -> int:
	if unit.visual!="attack" or unit.job!=301 or not session.departure.get("map02_pursuit",false):return -1
	var phase: Dictionary=session.phases.get(unit.instance_id,{})
	return phase.start if phase.has("finish") and phase.get("stage")=="attack" else -1


# End clock, catalog step and layer indices come from original draw submissions.
static func patrol_layers(pose: Dictionary, age: int) -> Array:
	var runs: Array=patrol_draws[str(pose.animation)]
	var selected: Array=runs.back()
	for run in runs:
		if age<run[0]:
			selected=run
			break
	var layers: Array=pose.steps[int(selected[1])].layers
	return selected[2].map(func(index):return layers[int(index)])


func _draw_pose(canvas: CanvasItem, ground: Vector2, skin: Dictionary, pose: Dictionary,
		action: String, ticks: int, wall_light: bool) -> void:
	var picked := pose_step(pose,action,ticks)
	if picked.is_empty(): return
	_draw_layers(canvas,ground,skin,pose,picked.step.layers,wall_light)


func _draw_layers(canvas: CanvasItem,ground: Vector2,skin: Dictionary,pose: Dictionary,layers: Array,wall_light: bool) -> void:
	for layer in layers:
		var entry: Dictionary = skin.frames[str(layer.frame)]
		if not sprites.has(entry.file) and skin.get("textures",{}).has(entry.file):
			sprites[entry.file]=skin.textures[entry.file]
		if not sprites.has(entry.file):
			var path := String(entry.file)
			if not path.begins_with("res://"): path="res://assets/school_field/"+path
			sprites[entry.file]=Atlas.load_tile(path)
		var rect := Anim.layer_rect(entry,layer)
		var flip := Anim.combined_flip(layer,pose.flags)
		if flip.x:
			rect.position.x = -rect.end.x
			rect.size.x = -rect.size.x
		if flip.y:
			rect.position.y = -rect.end.y
			rect.size.y = -rect.size.y
		rect.position += ground
		# 40B0F0 reads descriptor byte 7 as the intensity of blend mode 2.
		var tint := Color.WHITE
		if wall_light:
			tint.a = int(layer.palette) / 255.0
		canvas.draw_texture_rect(sprites[entry.file],rect,false,tint)


func _ready() -> void:
	wall_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add_child(low_light)
	add_child(actors)
	add_child(light)
	add_child(feedback)
	feedback.draw.connect(_draw_feedback)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	zoom = 1.0
	fit_mode = false


func hit_rect(unit: Dictionary) -> Rect2:
	var role: int = unit.character_id
	var index: int = hit_indices[role-300] if role >= 300 and role < 300+hit_indices.size() else 0
	var row := index*4
	var center := Vector2(hit_shapes.decode_s8(row),hit_shapes.decode_s8(row+1))
	var half := Vector2(hit_shapes[row+2],hit_shapes[row+3])
	return Rect2(origin+session.position(unit)+center-half,half*2)


func pick_unit(at: Vector2) -> Dictionary:
	var picked := {}
	for unit in session.units:
		if unit.source_state!=1 or unit.limits.hp<=0:continue
		if visible_cells[unit.cell.y*session.field_width+unit.cell.x]==0:continue
		var body := hit_rect(unit)
		if body.intersects(Rect2(at,Vector2.ZERO),true) and (picked.is_empty() or _drawn_before(picked,unit)):
			picked=unit
	return picked


func _range_mask(radius: int) -> PackedByteArray:
	if "weapon_masks" in session and radius < session.weapon_masks.size(): return session.weapon_masks[radius]
	return range_masks[radius]


func reveal() -> void:
	var positions := []
	# 47E460 includes friendly facilities. 4DDBB0 reads each unit's
	# sight radius from record +2C (named attack_rate in the shared export).
	for member in session.units:
		if member.side == 0 and member.source_state == 1 and member.limits.hp > 0:
			positions.append(Vector3i(member.cell.x, member.cell.y, member.combat.attack_rate))
	if observers == positions and visible_cells.size() == session.field_width*session.field_height: return
	observers = positions
	var width := session.field_width
	var height := session.field_height
	seen.resize(width * height)
	visible_cells.resize(seen.size())
	visible_cells.fill(0)
	for observer: Vector3i in positions:
		var cell := Vector2i(observer.x, observer.y)
		var reach := observer.z
		var mask: PackedByteArray = _range_mask(reach)
		for dy in range(-reach,reach+1):
			for dx in range(-reach,reach+1):
				var tile := cell + Vector2i(dx,dy)
				if not session.inside(tile) or mask[(dy+reach)*(2*reach+1)+dx+reach]==0: continue
				var index := tile.y * width + tile.x
				visible_cells[index] = 1
				seen[index] = 1
	var fog := Image.create_empty(width,height,false,Image.FORMAT_RGBA8)
	fog.fill(Color.TRANSPARENT)
	for y in height:
		for x in width:
			var index := y*width+x
			if seen[index] == 0: fog.set_pixel(x,y,Color.BLACK)
			elif visible_cells[index] == 0: fog.set_pixel(x,y,Color(0,0,0,0.42))
	if miniature: miniature.update(fog)
	else: miniature=ImageTexture.create_from_image(fog)


func _draw() -> void:
	if not session or not session.ready or not texture:return
	draw_texture(texture,origin)
	if miniature:
		draw_texture_rect(miniature,Rect2(origin,texture.get_size()),false)
	var selected: Dictionary=session.find_unit(session.selected_id)
	if show_selection and selection_ids.size()==1 and not selected.is_empty() and selected.source_state==1:
		var reach := clampi(skill_reach if skill_reach>=0 else int(selected.combat.attack_range),0,32)
		var mask: PackedByteArray = _range_mask(reach)
		for dy in range(-reach,reach+1):
			for dx in range(-reach,reach+1):
				if mask[(dy+reach)*(2*reach+1)+dx+reach]!=0:
					var position_: Vector2=Vector2(selected.cell+Vector2i(dx,dy))*Vector2(32,16)
					draw_rect(Rect2(origin+position_,Vector2(32,16)),Color(0.04,0.3,0.57,0.17))
	ordered.clear()
	for unit in session.units:
		if unit.source_state!=1 or unit.limits.hp<=0:continue
		if visible_cells[unit.cell.y*session.field_width+unit.cell.x]==0:continue
		if not Rect2(Vector2(-80,-32),size+Vector2(160,200)).has_point(origin+session.position(unit)) and not Rect2(Vector2.ZERO,size).intersects(hit_rect(unit),true):continue
		ordered.append(unit)
	ordered.sort_custom(_drawn_before)
	light.refresh(self,ordered)
	feedback.queue_redraw()


# Each visible pose has its own material and keeps its place in foot-depth order.
func _refresh_actor_layers() -> Dictionary:
	paint_units = ordered.duplicate()
	for effect: Dictionary in light.owners.values():
		if effect.unit not in ordered:paint_units.append(effect.unit)
	if paint_units.size() != ordered.size():paint_units.sort_custom(_drawn_before)
	var hosts := {}
	while actors.get_child_count() < paint_units.size():
		var layer := Node2D.new()
		var index := actors.get_child_count()
		layer.draw.connect(_draw_actor.bind(layer,index))
		light.add_foot_layers(layer)
		actors.add_child(layer)
	for index in actors.get_child_count():
		var layer := actors.get_child(index) as Node2D
		if layer.has_meta("sentry"):layer.get_meta("sentry").hide()
		layer.visible = index < paint_units.size()
		if layer.visible:
			hosts[paint_units[index].instance_id] = layer
			layer.material = wall_material if paint_units[index].character_id in range(411,415) else null
			var unit: Dictionary=paint_units[index]
			if unit.has("sentry_action") and unit.limits.hp>0 and unit in ordered:
				sentry.present(layer,unit,session.catalog.skins[unit.skin_key],origin+session.position(unit),animation_clock(),wall_material)
			layer.queue_redraw()
	return hosts


func flinch_pose(unit: Dictionary, skin: Dictionary, clock: int) -> Dictionary:
	if not unit.has("flinch_clock") or unit.limits.hp<=0:return {}
	var age: int=clock-unit.flinch_clock
	var heavy: bool=unit.get("flinch_heavy",false)
	var recover:=61 if heavy else 46
	var finish:=90 if heavy else 60
	if age<0 or (age>=finish and unit.visual!="idle"):return {}
	# 478850 and 478BC0 switch to the normal recovery at different ages.
	if age>=recover and age<finish and skin.actions.has("basic_recover"):
		var pose: Dictionary=skin.actions.basic_recover[pose_slot(unit,unit.flinch_facing)]
		return {"skin":skin,"pose":pose,"action":"basic_recover","ticks":age-recover}
	# The final action 2 is distinct from the field's ordinary idle action 1.
	var hit:=flinch.pose(skin,2 if age>=finish else unit.flinch_action,unit.flinch_facing)
	if not hit.is_empty():
		hit.action="flinch"
		hit.ticks=age-finish if age>=finish else age
	return hit


func _draw_actor(layer: Node2D, index: int) -> void:
	if index >= paint_units.size() or paint_units[index] not in ordered: return
	if layer.has_meta("sentry") and layer.get_meta("sentry").visible:return
	var unit: Dictionary = paint_units[index]
	var ground: Vector2 = origin+session.position(unit)
	var skin: Dictionary = skin_overrides.get(unit.skin_key,session.catalog.skins[unit.skin_key])
	if unit.has("flinch_clock"):
		var hit:=flinch_pose(unit,skin,animation_clock())
		if not hit.is_empty():
			_draw_pose(layer,ground,hit.skin,hit.pose,hit.action,hit.ticks,false)
			return
	var start:=patrol_attack_start(unit)
	if start>=0:
		var pose: Dictionary=skin.actions.attack[pose_slot(unit,unit.facing)]
		_draw_layers(layer,ground,skin,pose,patrol_layers(pose,animation_clock()-start),false)
		return
	var action: String = unit.visual
	var specific: String = unit.get("presentation_skill","basic")+"_"+action
	if skin.actions.has(specific): action=specific
	draw_unit_pose(layer,unit,ground,action,unit.get("field_cast_facing",unit.facing),animation_clock()-unit.visual_started_frame*2,layer.material!=null)


func shows_vitals(unit: Dictionary) -> bool:
	# 46CF37 always draws the player's units and relation zero. Other
	# relations need the selection bit. The single-player row is at 618568.
	return unit.side in [0,4] or unit.instance_id in selection_ids


func _draw_feedback() -> void:
	for unit:Dictionary in ordered:
		var feet:Vector2=(origin+session.position(unit)).floor()
		var visible_bars := shows_vitals(unit)
		if visible_bars:draw_vitals(feedback,feet,unit.limits)
		if visible_bars and session.has_method("cast_width"):
			var width: int=session.cast_width(unit.instance_id,animation_clock()%2)
			if width>0:feedback.draw_rect(Rect2(feet+Vector2(-20,7),Vector2(width,1)),Color.CYAN)
		if unit.character_id in range(387,407) and unit.side!=7:
			var cap: int = session.Progression.capture_hold_limit(unit.side)
			var gauge := feet+Vector2(-32,-50 if unit.character_id in range(393,399) or unit.character_id in [405,406] else -88)
			feedback.draw_rect(Rect2(gauge,Vector2(64,9)),Color8(32,32,32))
			var width := 60*clampi(unit.capture_hold,0,cap)/maxi(1,cap)
			feedback.draw_rect(Rect2(gauge+Vector2(2,1),Vector2(width,7)),Color8(128,255,0))
	# 46B6DF submits the ground effect at 0x320, below selected-unit markers.
	if ground_frame>=0:
		feedback.draw_texture(ground_frames[ground_frame],origin+Vector2(ground_center)+ground_offsets[ground_frame])
	_draw_results()
	if session.has_method("cast_width") and combat_sheet!=null:
		for unit:Dictionary in ordered:
			var started := maxi(unit.get("barrier_started",-1), unit.get("magic_ward_started",-1))
			if started < 0:continue
			var age:int=session.elapsed+animation_clock()%2-started
			if age<0 or age>=41:continue
			var shift:=Vector2(8,-6) if age in range(6,13) else Vector2(2,0) if age in range(19,25) else Vector2(0,-1) if age>=25 else Vector2.ZERO
			var at:Vector2=(origin+session.position(unit)).floor()+Vector2(-32,-52)+shift
			feedback.draw_texture_rect_region(combat_sheet,Rect2(at,Vector2(64,16)),Rect2(0,240,64,16))
	# Native draw order 0x352 places every selected marker above the scene.
	if show_selection and not selection_frames.is_empty():
		var marker: int = selection_frame()
		for unit: Dictionary in ordered:
			if unit.instance_id in selection_ids:
				feedback.draw_texture(selection_frames[marker],origin+session.position(unit).floor()+selection_offsets[marker])


# COMMON 180, descriptor table 619748. The native renderer follows the
# target, even when the lethal hit has removed its normal field pose.
static func result_pose(damage: int, age: int) -> Dictionary:
	var miss:=damage<0
	if age<0 or age>=(41 if miss else 48):return {}
	var ends: Array=[6,13,19,25] if miss else [4,9,13,17]
	var step:=0
	while step<4 and age>=ends[step]:step+=1
	var offset:Vector2=[Vector2.ZERO,Vector2(8,-6),Vector2.ZERO,Vector2(2,0),Vector2(0,-1)][step]
	var rise:=0 if miss else maxi(0,age-16)
	return {"offset":offset+Vector2(0,-2*rise),"alpha":1.0-4*rise/255.0}


func _draw_results() -> void:
	if combat_sheet==null or not "combat_feedback" in session:return
	var now:=animation_clock()
	for event in session.combat_feedback:
		if not event.has("damage"):continue
		var age:int=now-2*event.frame
		var guard:bool=event.get("reaction",0)==4
		var pose:=result_pose(event.damage,age)
		if pose.is_empty():continue
		var target:Dictionary=session.find_unit(event.target)
		if target.is_empty() or not session.inside(target.cell):continue
		if visible_cells[target.cell.y*session.field_width+target.cell.x]==0:continue
		# Centre the native scatter range without advancing the gameplay RNG.
		var point:Vector2=(origin+session.position(target)).floor()+pose.offset
		if guard:
			if age<27:
				var shift:=Vector2(8,-6) if age in range(4,9) else Vector2(2,0) if age in range(13,17) else Vector2(0,-1) if age>=17 else Vector2.ZERO
				feedback.draw_texture_rect_region(combat_sheet,Rect2((origin+session.position(target)).floor()+Vector2(-23,-52)+shift,Vector2(46,16)),Rect2(2,7,46,16))
			continue
		if event.damage<0:
			feedback.draw_texture_rect_region(combat_sheet,Rect2(point+Vector2(-17,-51),Vector2(35,14)),Rect2(55,9,35,14))
			continue
		var digits:=str(mini(event.damage,999999))
		point+=Vector2(-3-5*digits.length()-7,-58)
		for digit in digits:
			var source:=Rect2(1+16*int(digit),81 if target.controllable else 33,14,22)
			feedback.draw_texture_rect_region(combat_sheet,Rect2(point,source.size),source,Color(1,1,1,pose.alpha))
			point.x+=10


static func draw_vitals(canvas: CanvasItem, feet: Vector2, limits: Dictionary) -> void:
	canvas.draw_rect(Rect2(feet+Vector2(-22,0),Vector2(44,9)),Color8(32,32,32))
	for n in 2:
		var key: String = ["hp","mp"][n]
		var length: int = (limits[key]*100/maxi(1,limits[key+"_max"]))*40/100
		canvas.draw_rect(Rect2(feet+Vector2(-20,1+n*3),Vector2(length,2)),Color.RED if n==0 else Color.GREEN)


func _drawn_before(a: Dictionary, b: Dictionary) -> bool:
	# cell already points at the next tile while the sprite is still walking.
	# Use the same interpolated feet for depth and for the sprite position.
	var ay: float=session.position(a).y
	var by: float=session.position(b).y
	if ay!=by: return ay<by
	return a.instance_id<b.instance_id
