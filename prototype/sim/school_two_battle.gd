extends RefCounted
## T0002 block 1 uses the numbered MAP02 event cells; 433040 samples bit 0.
var searched_first_region := false

const SEARCH_SHA := "3c339f65898a193151db3540d81a6c1cb6d4b95131411222bf1c9bec0ab25639"
const Patrol := preload("res://sim/school_map02_patrol.gd")
var patrol: Patrol
var roam: Dictionary
var guard_profiles: Array[PackedByteArray] = []
var slot_profiles: Array = []
var first_slot := 0

func load_guard_search() -> bool:
	var raw := FileAccess.get_file_as_string("res://data/school_map02_guard_search.json").replace("\r\n","\n")
	if raw.sha256_text()!=SEARCH_SHA:return false
	var data: Dictionary=JSON.parse_string(raw)
	first_slot=int(data.first_slot)
	for hex: String in data.profiles:guard_profiles.append(hex.hex_decode())
	slot_profiles=data.slots
	roam=data.roam
	return true

func _fixed_foot(s, unit: Dictionary) -> Vector2i:
	# 47AED0 compares the fixed world feet. The renderer's sub-frame
	# accumulator must not change a tie when this trace is played back.
	if unit.has("native_pixel_fp"):return unit.native_pixel_fp
	var frames: int=unit.get("movement_frames",s.catalog.interaction.move_interval)
	var age:=clampi(s.frame-int(unit.move_started_frame),0,frames)
	var start: Vector2i=(unit.from_cell*Vector2i(32,16)+Vector2i(16,8))*65536
	var delta: Vector2i=(unit.cell-unit.from_cell)*Vector2i(32,16)*65536
	return start+Vector2i(int(delta.x)*age/frames,int(delta.y)*age/frames)

func interval(s,id: int) -> int:
	var slot: int=s.reserves[id].work_index
	return guard_profiles[slot_profiles[first_slot-slot]].decode_s32(0)

func waits_after_loss(s,id: int) -> bool:
	var slot: int=s.reserves[id].work_index
	var ai: PackedByteArray=guard_profiles[slot_profiles[first_slot-slot]]
	# The extracted profile starts at +0C. 477CAE checks +14 and
	# 477D32 dispatches +15 == 0 to action 2.
	return ai[8]==1 and ai[9]==0

func guard_target(s, unit: Dictionary, clocks := 2, rolls=null, fresh:=false) -> int:
	var slot: int=s.reserves[unit.instance_id].work_index
	var ai: PackedByteArray=guard_profiles[slot_profiles[first_slot-slot]]
	# MAP02's ordinary hostile skills use the distance priority, and its gates have no attack.
	if unit.side!=5 or ai[4]!=1 or unit.combat.attack_class==0:return -1
	var sight: int=unit.combat.attack_rate
	var previous: Dictionary={} if fresh else s.find_unit(unit.target)
	if not previous.is_empty():
		if s._admitted(unit,previous):
			# 477980 checks weapon reach before the pursuit sight test (47C210).
			if s.student_orders._in_mask(s,unit.cell,previous.cell,unit.combat.attack_range):return previous.instance_id
			if ai[8]==1 and not s.student_orders._in_mask(s,unit.cell,previous.cell,sight):previous={}
		else:previous={}
		if previous.is_empty():
			unit.path=[]
			unit.destination=Vector2i(-1,-1)
	var existing: int=previous.get("instance_id",-1)
	if existing>=0 and ai[15]!=1:return existing
	# The patrol checks once per original clock. Older campaigns batch pairs.
	var count: int=unit.get("guard_search_count",0)+clocks
	if count<ai.decode_s32(0):
		unit.guard_search_count=count
		return existing
	unit.guard_search_count=0
	var best: int=-1
	var distance:=0x7fffffffffffffff
	var foot:=_fixed_foot(s,unit)
	for ally in s.controlled_units():
		if ally.source_state!=1 or not s._admitted(unit,ally) or not s.student_orders._in_mask(s,unit.cell,ally.cell,sight):continue
		var delta:=(_fixed_foot(s,ally)-foot).abs()
		var cost: int=delta.x+delta.y
		if cost<distance:
			distance=cost
			best=ally.instance_id
	if existing<0 or best==existing:return best
	if best>=0 and (rolls if rolls!=null else s.rng).randi()%100<ai[7]:return best
	return existing

func result(s, unavailable: bool) -> int:
	for unit in s.controlled_units():
		if s._on_region(unit, "2"):
			# Block 1 sub 2 writes bit 0. The exit takes priority over time and defeat.
			var owned := 0
			# 5FF758 holds source actor numbers 1, 2, 3 and the -1 sentinel.
			for id in [1249,1248,1247]:
				var object: Dictionary = s.find_unit(id)
				if object.source_state != 0 and object.side == 0:
					owned += 1
			if owned < 3:
				return 8
			return 2 if s._own_casualties == 0 else 5
	if s.remaining_ticks == 0:
		return 11
	if unavailable:
		return 14
	if not searched_first_region:
		for unit in s.controlled_units():
			if s._on_region(unit, "1"):
				searched_first_region = true
				s._event_pages = s._pages(1, 1)
				s._event_index = 0
				s._ending_phase = "event20"
				s._accumulator = 0.0
				break
	return -1
