extends RefCounted

const SKILL_SHA := "d7ad078de6a36841b0b7701a3044cab04fe3081f0533fdbdd78b366cded4510e"
static var skills: Dictionary={}


static func skill_catalog() -> Dictionary:
	if skills.is_empty():
		var raw:=FileAccess.get_file_as_string("res://assets/school_january_skills/catalog.json").replace(String.chr(13),"")
		if raw.sha256_text()==SKILL_SHA:skills=Limits._source_numbers(JSON.parse_string(raw))
	return skills


const RECOVERY_SHA := "0fb6effa9cd33231aa33b72e9a35d712f9d80a1206a10d506a28c4cf45b4637d"
static var recovery: Dictionary={}

static func recovery_catalog() -> Dictionary:
	if recovery.is_empty():
		var raw:=FileAccess.get_file_as_string("res://assets/school_january_recovery/catalog.json").replace(String.chr(13),"")
		if raw.sha256_text()==RECOVERY_SHA:recovery=Limits._source_numbers(JSON.parse_string(raw))
	return recovery


const Path := preload("res://sim/school_january_path.gd")
const Limits := preload("res://sim/school_combat_limits.gd")
const MANIFEST_SHA := {37:"54ab8f8345bbf77d7dfc88d8b45dc6571efb6419cef5197b61ac017cfeaa6517",48:"ce65bfeece9f1e5ca00a182848158d0ed3d41eff1f723d6204715e02722467cc"}
static var manifests := {}
static var terrain_rates: Array=[]
static var search_rules: Dictionary={}
static var abyss_search: Dictionary={}


static func search_settings(scene: int) -> Dictionary:
	var rows: Dictionary=abyss_search if scene>=48 else search_rules
	if rows.is_empty():
		var asset: String="school_january_abyss_search" if scene>=48 else "school_january_search"
		var expected: String="bca0ae2aaec623aaf99fd8c735702a1b9daa84cac02fb922230bd06f2daa0200" if scene>=48 else "744bbc575008601214b924199b230a529b852555d4f1bf206ee148b0c5f502b8"
		var raw:=FileAccess.get_file_as_string("res://data/"+asset+".json").replace(String.chr(13),"")
		if raw.sha256_text()!=expected:return {}
		rows.merge(Limits._source_numbers(JSON.parse_string(raw)))
	return rows


static func guard_target(s,unit: Dictionary) -> int:
	var rows:=search_settings(s.scene_id)
	if not rows.has(str(s.scene_id)):return -1
	var settings:Array=rows[str(s.scene_id)][1249-unit.instance_id]
	var previous:int=unit.target
	if previous>=0 and not s._admitted(unit,s.find_unit(previous)):previous=-1
	# 477980 only searches again during pursuit. Attack/recovery phases are
	# advanced separately by the session and do not enter this idle hook.
	if previous>=0 and settings[2]!=1:return previous
	var count:int=unit.get("january_search_count",0)+2
	if count<settings[0]:
		unit.january_search_count=count
		return previous
	unit.january_search_count=0
	var candidate:int=s.dungeon.patrol_driver.guard_target(s,unit)
	if previous<0 or candidate==previous:return candidate
	if candidate<0 or s.rng.randi()%100>=settings[1]:return previous
	return candidate


static func load_movement() -> bool:
	if not terrain_rates.is_empty():return true
	var raw:=FileAccess.get_file_as_string("res://data/school_january_movement.json").replace("\r\n","\n")
	if raw.sha256_text()!="32237fccbb86656928a6313faa61c0d06eeefd0b9ee60415da0dff8475aaa1f9":return false
	terrain_rates=Limits._source_numbers(JSON.parse_string(raw))
	return true


static func movement_due(s, unit: Dictionary) -> bool:
	# 470250 scales the +2E rate by 43B8B0's terrain percentage. The
	# original halves vertical displacement; a 32x16 cardinal cell costs
	# 32 unprojected pixels in either direction. One local tick is two counts.
	var terrain: int=s.catalog.cells[unit.cell.y*s.field_width+unit.cell.x][0]
	var mode: int=0 if unit.movement_type==4 else unit.movement_type
	var percent: int=terrain_rates[terrain][mode]
	if percent==0:percent=50
	var delta: int=int(unit.combat.movement_rate*percent*65536/10000)
	var next: Vector2i=unit.path[0]
	for other in s.units:
		if other.instance_id!=unit.instance_id and other.cell==next and other.side==unit.side and other.limits.hp>0 and unit.combat.movement_rate<=other.combat.movement_rate:
			delta/=2
			break
	if unit.get("motion_frame",-2)!=s.frame-1:unit.motion_credit=0
	unit.motion_frame=s.frame
	unit.motion_credit=int(unit.get("motion_credit",0))+2*delta
	if unit.motion_credit<32*65536:return false
	unit.motion_credit-=32*65536
	unit.movement_frames=maxi(1,ceili(32.0*65536.0/maxi(1,2*delta)))
	return true


static func projected_movement_due(s,unit: Dictionary) -> bool:
	# 47DEC0/470250 use the angle in projected pixels. X has 32 pixels per
	# cell and Y has 16. The original divides only the Y fixed-point output.
	var cell: Vector2i=unit.cell
	var next: Vector2i=unit.path[0]
	var size:=Vector2i(32,16)
	var fixed: Vector2i=unit.get("native_pixel_fp",(cell*size+size/2)*65536)
	var target:=next*size+size/2
	var mode: int=0 if unit.movement_type==4 else unit.movement_type
	var percent: int=terrain_rates[s.catalog.cells[cell.y*s.field_width+cell.x][0]][mode]
	var speed: float=unit.combat.movement_rate*(percent if percent!=0 else 50)/10000.0
	var occupied:=false
	for other in s.units:
		if other.instance_id!=unit.instance_id and other.cell==next and other.side==unit.side and other.limits.hp>0 and unit.combat.movement_rate<=other.combat.movement_rate:
			occupied=true
			break
	var counts: int=2+unit.get("native_pending_counts",0)
	if not unit.has("native_pixel_fp"):counts-=1
	unit.native_pending_counts=0
	for source_count in counts:
		var remaining:=target-fixed/65536
		if fixed/65536/size==next and (unit.path.size()>1 or (absi(remaining.x)<=2 and absi(remaining.y)<=2)):
			unit.native_pixel_fp=fixed
			unit.native_pending_counts=counts-source_count-1
			return true
		var direction:=Vector2(remaining).normalized()
		var dx:=int(minf(absf(remaining.x),direction.x*speed)*65536.0)
		var dy:=int(minf(absf(remaining.y),direction.y*speed)*65536.0)/2
		var step:=Vector2i(dx,dy)
		fixed+=step/2 if occupied else step
	unit.native_pixel_fp=fixed
	return false


static func manifest(root: int) -> Dictionary:
	if not MANIFEST_SHA.has(root):return {}
	if not manifests.has(root):
		var raw:=FileAccess.get_file_as_string("res://data/school_january_%d_floors.json"%root).replace("\r\n","\n")
		if raw.sha256_text()!=MANIFEST_SHA[root]:return {}
		manifests[root]=Limits._source_numbers(JSON.parse_string(raw))
	return manifests[root]


static func catalog_text(id: int) -> String:
	return FileAccess.get_file_as_string("res://assets/school_january_%d/catalog.json"%id).replace("\r\n","\n")


static func _parent(id: int, rows: Dictionary) -> Dictionary:
	var raw:=catalog_text(id)
	if raw.sha256_text()!=rows[str(id)].sha256:return {}
	return Limits._source_numbers(JSON.parse_string(raw))


static func hydrate(source: Dictionary, root: int, sid: int, rows: Dictionary) -> bool:
	if sid==root:return true
	if source.get("shared_catalog")!=root:return false
	var parent:=_parent(root,rows)
	if parent.is_empty():return false
	source.attack_rules=parent.attack_rules
	source.skins.merge(parent.skins)
	var scene: Dictionary=source.scenes[str(sid)]
	for key in ["spells","bow189_hex","formation_grid","player_skins","interaction"]:
		scene[key]=parent.scenes[str(root)][key]
	if scene.has("terrain_scene"):
		var id: int=scene.terrain_scene
		if id!=48+(sid-48)%5:return false
		var terrain:=parent if id==root else _parent(id,rows)
		if terrain.is_empty():return false
		for key in ["cells","passability","regions","dimensions","atlas","atlas_sha256"]:
			scene[key]=terrain.scenes[str(id)][key]
	return true


static func first_dungeon_result(s, unavailable: bool) -> int:
	# 435B70 and 435C30 both read event bit (3,0) before the loss predicate.
	if s.dungeon.escaped_id<0:return 14 if unavailable else -1
	if s.scene_id!=40 and not s._enemies_cleared():return 8
	return 2 if s._own_casualties==0 else 5
