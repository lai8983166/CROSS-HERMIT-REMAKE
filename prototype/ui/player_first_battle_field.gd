extends "res://ui/school_field_trial.gd".FieldCanvas
## Field coordinates exclude the 30-pixel header and use the original 32×16 cell.
const Atlas := preload("res://ui/original_ui_atlas.gd")
const Anim := preload("res://sim/anim_timeline.gd")
var seen := PackedByteArray()
var visible_cells := PackedByteArray()
var observers := []
var miniature: ImageTexture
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
const WALKER_SLOT := {"N":"S", "NE":"SE", "E":"E", "SE":"NE",
	"S":"N", "SW":"NW", "W":"W", "NW":"SW"}


static func pose_slot(unit: Dictionary, facing: String) -> String:
	if unit.character_id in [387,393,411]:
		# The object programs use these slots to pick faction artwork.
		return "NE" if unit.side==0 else "W" if unit.side==5 else "N"
	return WALKER_SLOT[facing]


func draw_unit_pose(canvas: CanvasItem, unit: Dictionary, ground: Vector2,
		action: String, facing: String, ticks: int) -> void:
	var skin: Dictionary = skin_overrides.get(unit.skin_key,session.catalog.skins[unit.skin_key])
	var pose: Dictionary = skin.actions[action][pose_slot(unit,facing)]
	var picked := Anim.step_at(pose,ticks,true)
	if picked.is_empty(): return
	for layer in picked.step.layers:
		var entry: Dictionary = skin.frames[str(layer.frame)]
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
		canvas.draw_texture_rect(sprites[entry.file],rect,false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	zoom = 1.0
	fit_mode = false


func hit_rect(unit: Dictionary) -> Rect2:
	# 46FD70 uses a unit-specific center offset and half extents from 615E5C.
	var half := Vector2(18,26)
	var offset_y := -26
	match int(unit.character_id):
		387: half=Vector2(22,72); offset_y=-62
		393: half=Vector2(24,24); offset_y=-14
		411: half=Vector2(12,40); offset_y=-24
	var ground: Vector2 = origin+session.position(unit)
	return Rect2(ground+Vector2(0,offset_y)-half,half*2)


func pick_unit(at: Vector2) -> Dictionary:
	var picked := {}
	var front := -INF
	for unit in session.units:
		if unit.source_state!=1 or unit.limits.hp<=0:continue
		if visible_cells[unit.cell.y*session.field_width+unit.cell.x]==0:continue
		var ground: Vector2=origin+session.position(unit)
		if ground.y>=front and hit_rect(unit).has_point(at):
			picked=unit
			front=ground.y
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
	var ordered := []
	for unit in session.units:
		if unit.source_state!=1 or unit.limits.hp<=0:continue
		if visible_cells[unit.cell.y*session.field_width+unit.cell.x]==0:continue
		if not Rect2(Vector2(-80,-32),size+Vector2(160,200)).has_point(origin+session.position(unit)):continue
		ordered.append(unit)
	ordered.sort_custom(_drawn_before)
	for unit: Dictionary in ordered:
		var ground: Vector2=origin+session.position(unit)
		var skin: Dictionary=skin_overrides.get(unit.skin_key,session.catalog.skins[unit.skin_key])
		var action: String=unit.visual
		var specific: String=unit.get("presentation_skill","basic")+"_"+action
		if skin.actions.has(specific):action=specific
		draw_unit_pose(self,unit,ground,action,unit.facing,(session.frame-unit.visual_started_frame)*2)
		var feet := ground.floor()
		draw_vitals(self,feet,unit.limits)
		if unit.character_id in [387,393] and unit.side!=7:
			var cap: int = session.Progression.capture_hold_limit(unit.side)
			var gauge := feet+Vector2(-32,-88 if unit.character_id==387 else -50)
			draw_rect(Rect2(gauge,Vector2(64,9)),Color8(32,32,32))
			var width := 60*clampi(unit.capture_hold,0,cap)/maxi(1,cap)
			draw_rect(Rect2(gauge+Vector2(2,1),Vector2(width,7)),Color8(128,255,0))
		if show_selection and unit.instance_id in selection_ids:
			var tip:=ground-Vector2(0,64)
			draw_polyline(PackedVector2Array([tip,tip+Vector2(-6,-13),tip+Vector2(6,-13),tip]),Color.WHITE,2.0)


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
