extends "res://sim/tests/test_base.gd"
const January:=preload("res://sim/school_january_dungeon.gd")
const Record:=preload("res://sim/school_sortie_record.gd")

func test_archived_four_floor_school_and_commands() -> void:
	var school:="res://sim/tests/mandatory_january_37_four_school.json"
	var path:="res://sim/tests/mandatory_january_37_four_trace.json"
	assert_eq(FileAccess.get_sha256(school),"bcb4a98c4da9ae3f4277aaf59cda751b6c11a4523f9ab5a1add47772de1da6c6")
	assert_eq(FileAccess.get_sha256(path),"d6e4154f6246473ba92599fbe979c6ccafc110404cd124c487ab7de79a2d3b25")
	var trace=preload("res://sim/all_result_role_replay.gd")._integers(JSON.parse_string(FileAccess.get_file_as_string(path)))
	assert_true(Record.valid_trace(trace,[13,5],37))
	assert_eq(trace.floors.map(func(f):return [f.ticks,f.commands.size()]),[[2998,209],[5677,400],[42263,964],[345,4]])
	trace.floors[3].commands[0]=[0,3,16,32,47]
	assert_false(Record.valid_trace(trace,[13,5],37))

class Field:
	var frame:=0
	var field_width:=2
	var catalog:={"cells":[[1],[1]]}
	var units: Array=[]
	var scene_id:=37
	var dungeon:={"escaped_id":-1}
	var _own_casualties:=0
	var cleared:=false
	func _enemies_cleared() -> bool:return cleared
	func guard_target(_field,_unit) -> int:return 7
	func find_unit(_id) -> Dictionary:return {"alive":true}
	func _admitted(_unit,target) -> bool:return target.alive

func test_guard_search_at_native_count_and_preservation_between_scans() -> void:
	var field:=Field.new()
	field.scene_id=39
	field.dungeon.patrol_driver=field
	var guard:={"instance_id":1238,"target":-1}
	for tick in 29:assert_eq(January.guard_target(field,guard),-1)
	guard.target=January.guard_target(field,guard)
	assert_eq(guard.target,7)
	assert_eq(guard.january_search_count,0)
	assert_eq(January.guard_target(field,guard),7)
	assert_eq(guard.january_search_count,2)
	field.dungeon.erase("patrol_driver")

func test_original_escape_and_final_priority() -> void:
	var field:=Field.new()
	assert_eq(January.first_dungeon_result(field,false),-1)
	assert_eq(January.first_dungeon_result(field,true),14)
	field.dungeon.escaped_id=3
	assert_eq(January.first_dungeon_result(field,true),8)
	field.cleared=true
	assert_eq(January.first_dungeon_result(field,false),2)
	field._own_casualties=1
	assert_eq(January.first_dungeon_result(field,false),5)
	field.scene_id=40
	field.cleared=false
	assert_eq(January.first_dungeon_result(field,false),5)

func test_original_terrain_and_occupancy_rate() -> void:
	assert_true(January.load_movement())
	var field:=Field.new()
	var u:={"cell":Vector2i.ZERO,"movement_type":0,"combat":{"movement_rate":100},"path":[Vector2i.RIGHT],"instance_id":1,"side":0,"limits":{"hp":1}}
	field.units=[u]
	for i in range(1,14):
		field.frame=i
		assert_false(January.movement_due(field,u))
	field.frame=14
	assert_true(January.movement_due(field,u))
	var ally:=u.duplicate(true)
	ally.cell=Vector2i.RIGHT
	ally.instance_id=2
	field.units.append(ally)
	for i in range(50,76):
		field.frame=i
		assert_false(January.movement_due(field,u))
	field.frame=76
	assert_true(January.movement_due(field,u))

func test_floor_specific_command_bounds() -> void:
	var rows:=January.manifest(37)
	assert_eq(rows.keys().size(),4)
	assert_eq(rows["39"].dimensions,[96,144])
	assert_eq(rows["40"].templates,7)
	var t:={"version":1,"ticks":1,"overflow":false,"commands":[]}
	var floors:=[t,t,t,t.duplicate(true)]
	floors[3].commands=[[0,3,1,31,47]]
	assert_true(Record.valid_trace({"version":2,"floors":floors},[13,5],37))
	floors[3].commands=[[0,3,1,32,47]]
	assert_false(Record.valid_trace({"version":2,"floors":floors},[13,5],37))
	assert_false(Record.valid_trace(t,[13,4],37))


func test_original_octants_compression_and_obstacle_costs() -> void:
	var path:=January.Path
	var open: Array=[]
	open.resize(36)
	open.fill(1)
	assert_eq(path.find(open,6,6,Vector2i.ZERO,Vector2i(5,5),{}),path.raster(Vector2i.ZERO,Vector2i(5,5)))
	assert_eq(path.find([1,0,0,1],2,2,Vector2i.ZERO,Vector2i.ONE,{}),[Vector2i.ONE])
	var grid: Array=[]
	for row in ["001000","001000","000000","001000","001000"]:
		for c in row:grid.append(int(c=="0"))
	var wall_goal:=Vector2i(5,1)
	var expected:=path.raster(Vector2i(0,1),Vector2i(2,2))
	expected.append_array(path.raster(Vector2i(2,2),wall_goal))
	assert_eq(path.find(grid,6,5,Vector2i(0,1),wall_goal,{}),expected)
	var blocked:={Vector2i(1,2):true,Vector2i(2,2):true,Vector2i(3,2):true,Vector2i(5,2):true}
	assert_eq(path.find(open,6,6,Vector2i(0,2),Vector2i(5,2),blocked),[Vector2i(1,3),Vector2i(2,3),Vector2i(3,3),Vector2i(4,3),Vector2i(5,2)])


func test_original_diagonal_fixed_position_and_duration() -> void:
	assert_true(January.load_movement())
	var terrain:=0
	while January.terrain_rates[terrain][0]!=100:terrain+=1
	var field:=Field.new()
	field.field_width=7
	var cells: Array=[]
	cells.resize(49)
	cells.fill([terrain])
	field.catalog={"cells":cells}
	var u:={"cell":Vector2i(3,3),"movement_type":0,"combat":{"movement_rate":500},"path":[Vector2i(4,4),Vector2i(5,5),Vector2i(6,6)],"instance_id":1,"side":0,"limits":{"hp":1}}
	field.units=[u]
	var ticks:=0
	while not u.path.is_empty() and ticks<32:
		ticks+=1
		if January.projected_movement_due(field,u):u.cell=u.path.pop_front()
		if ticks==1:assert_eq(u.native_pixel_fp,Vector2i(7633117,3743287))
		if ticks==2:assert_eq(u.native_pixel_fp,Vector2i(8205003,3903209))
	assert_eq(ticks,16)

func test_new_and_legacy_navigation_trace_formats() -> void:
	var single:={"version":1,"ticks":400,"commands":[],"overflow":false}
	assert_true(Record.valid_trace({"version":3,"floors":[single]},[13,5],37))
	assert_false(Record.valid_trace({"version":3,"floors":[single]},[13,5],48))
	assert_false(Record.valid_trace({"version":2,"floors":[single]},[13,5],37))
	var current:=single.duplicate(true)
	current.commands=[[0,12,28,1246],[1,13,30,30,35]]
	assert_true(Record.valid_trace({"version":3,"floors":[current]},[13,5],37))
	assert_false(Record.valid_trace({"version":3,"floors":[]},[13,5],37))
	var excess:=current.duplicate(true)
	excess.commands=[[0,13,30,64,35]]
	assert_false(Record.valid_trace({"version":3,"floors":[excess]},[13,5],37))


func test_original_january_skill_rows_and_pose() -> void:
	var data:=January.skill_catalog()
	var nova:=String(data["75"]).hex_decode()
	var ward:=String(data["55"]).hex_decode()
	assert_eq([nova.decode_u16(8),nova.decode_u16(10),nova.decode_u16(14),nova.decode_u16(32)],[50,420,120,500])
	assert_eq([ward.decode_u16(8),ward.decode_u16(28),ward.decode_u16(32)],[60,9000,10])
	assert_true(data.jobs.has("9"))
	assert_true(data.frames.has("job9_v4"))
