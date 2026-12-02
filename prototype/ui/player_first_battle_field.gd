extends "res://ui/school_field_trial.gd".FieldCanvas
## Field coordinates exclude the 30-pixel header and use the original 32×16 cell.
const Atlas := preload("res://ui/original_ui_atlas.gd")
const Anim := preload("res://sim/anim_timeline.gd")
var seen := PackedByteArray()
var visible_cells := PackedByteArray()
var observers := []
var miniature: ImageTexture
var show_selection := false
var skill_reach := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	zoom = 1.0
	fit_mode = false


func pick_unit(at: Vector2) -> Dictionary:
	var picked := {}
	var front := -INF
	for unit in session.units:
		if unit.source_state!=1 or unit.limits.hp<=0:continue
		if visible_cells[unit.cell.y*session.field_width+unit.cell.x]==0:continue
		var ground: Vector2=origin+session.position(unit)
		if ground.y>=front and Rect2(ground-Vector2(17,49),Vector2(34,52)).has_point(at):
			picked=unit
			front=ground.y
	return picked


func reveal() -> void:
	var positions := []
	# 47E460 includes friendly facilities. 4DDBB0 reads each unit's
	# sight radius from record +2C (named attack_rate in the shared export).
	for member in session.units:
		if member.side == 0 and member.source_state == 1 and member.limits.hp > 0:
			positions.append(Vector3i(member.cell.x, member.cell.y, member.combat.attack_rate))
	if observers == positions: return
	observers = positions
	var width := session.field_width
	var height := session.field_height
	seen.resize(width * height)
	visible_cells.resize(seen.size())
	visible_cells.fill(0)
	for observer: Vector3i in positions:
		var cell := Vector2i(observer.x, observer.y)
		var reach := observer.z
		var mask: PackedByteArray = session.weapon_masks[reach]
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
	if show_selection and not selected.is_empty() and selected.source_state==1:
		var reach: int=skill_reach if skill_reach>=0 else selected.combat.attack_range
		var mask: PackedByteArray=session.weapon_masks[reach]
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
	ordered.sort_custom(func(a,b):return a.cell.y<b.cell.y)
	for source_unit: Dictionary in ordered:
		var unit := source_unit
		if unit.character_id in [387,393,411]:
			# Object DXANIM directional slots select faction art (blue, red,
			# green or neutral). A walker's facing would hide a south-facing gate.
			unit=source_unit.duplicate()
			unit.facing="NW" if unit.side==0 else "W" if unit.side==5 else "N"
		var ground: Vector2=origin+session.position(unit)
		var skin: Dictionary=session.catalog.skins[unit.skin_key]
		var action: String=unit.visual
		var specific: String=unit.get("presentation_skill","basic")+"_"+action
		if skin.actions.has(specific):action=specific
		var pose: Dictionary=skin.actions[action][unit.facing]
		var picked := Anim.step_at(pose,(session.frame-unit.visual_started_frame)*2,true)
		if picked.is_empty():continue
		for layer in picked.step.layers:
			var entry: Dictionary=skin.frames[str(layer.frame)]
			if not sprites.has(entry.file):
				var path: String=entry.file if String(entry.file).begins_with("res://") else "res://assets/school_field/"+entry.file
				sprites[entry.file]=Atlas.load_tile(path)
		_draw_student(unit,ground)
		var bar_width := 42 if unit.controllable else 58
		draw_rect(Rect2(ground+Vector2(-bar_width/2,-1),Vector2(bar_width,5)),Color8(71,13,3))
		draw_rect(Rect2(ground+Vector2(-bar_width/2,0),Vector2(bar_width*float(unit.limits.hp)/unit.limits.hp_max,3)),Color8(74,238,0))
		if show_selection and session.selected_id==unit.instance_id:
			var tip:=ground-Vector2(0,64)
			draw_polyline(PackedVector2Array([tip,tip+Vector2(-6,-13),tip+Vector2(6,-13),tip]),Color.WHITE,2.0)
