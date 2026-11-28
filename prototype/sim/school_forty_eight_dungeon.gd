extends RefCounted
## T0048 starts the selected targets and repeats waves from four source timers.
const Roles := preload("res://sim/all_result_role_replay.gd")
const RULES_PATH := "res://data/school_january_abyss.json"
const RULES_SHA := "a9a59bddb9932e2ed54a83177f1e34e81c9cb435c2c2f62b4f9a111beb24a792"
var target_count := 0
var wave_slots := {}
var candidates := {}

func start(s) -> void:
	if s.scene_id==68:return
	var raw:=FileAccess.get_file_as_string(RULES_PATH).replace(String.chr(13),"")
	if raw.sha256_text()!=RULES_SHA:push_error("January dungeon rules changed");return
	var data: Dictionary=Roles._integers(JSON.parse_string(raw)).floors[str(s.scene_id)]
	target_count=data.target_count
	var cells: Array=data.target_cells
	for i in target_count:
		var cell: Array=cells[s.rng.randi()%cells.size()] if target_count==1 and cells.size()>1 else cells[i]
		# T0048 opcode 112 calls 4987C0, which supplies radius 10 to 47FCF0.
		s._activate(1249-i,Vector2i(cell[0],cell[1]),10)
	for wave in data.waves:wave_slots[wave.slot]=wave.duplicate(true)
	for row in s.scene_scripts:
		if row.block!=0 or row.sub not in [20,21,22,23]:continue
		var groups: Array=[]
		for cmd in row.commands:
			if cmd.opcode==136 and cmd.values[0]==32:groups.append(cmd.values[1])
		candidates[row.sub]=groups

func advance(s) -> void:
	for slot in range(16):
		if not wave_slots.has(slot) or wave_slots[slot].due>s.elapsed:continue
		var wave: Dictionary=wave_slots[slot]
		wave_slots.erase(slot)
		for pending in wave_slots:
			if pending>slot:wave_slots[pending].due+=2
		var groups: Array=candidates[wave.sub].duplicate()
		for i in groups.size():
			var a: int=s.rng.randi()%groups.size()
			var b: int=s.rng.randi()%groups.size()
			var old: int=groups[a]
			groups[a]=groups[b]
			groups[b]=old
		for group in groups:
			if s.units.any(func(u):return u.get("group",0)==group and u.side==5 and u.source_state==1):continue
			for unit in s.units:
				if unit.get("group",0)==group and unit.source_state in [2,3,4]:unit.source_state=2
			s._spawn_group(group,Vector2i(wave.cell[0],wave.cell[1]),5)
			break
		for next_slot in range(16):
			if not wave_slots.has(next_slot):
				wave.due=s.elapsed+wave.delay[0]+int(s.rng.randi()%(1+wave.delay[1]-wave.delay[0]))
				wave_slots[next_slot]=wave
				break
		return

func result(s, unavailable: bool) -> int:
	if s.scene_id==68:
		if s.dungeon.escaped_id>=0:return 2 if s._own_casualties==0 else 5
		return 14 if unavailable else -1
	var achieved: bool=target_count>0
	for i in target_count:
		var unit: Dictionary=s.find_unit(1249-i)
		if unit.is_empty() or unit.source_state not in [2,3,4]:achieved=false;break
	if achieved and s.controlled_units().any(func(u):return u.side in [0,1,2,3] and s._on_region(u,"1")):
		if s.elapsed<=18000:return 2 if s._own_casualties==0 else 5
		return 8 if s.elapsed<=54000 else 11
	return 14 if unavailable else -1
