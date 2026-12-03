extends RefCounted
## Player ground orders on the original tactical grid.
const Fine := preload("res://sim/school_january_path.gd")
const Regions := preload("res://sim/school_region_route.gd")
const TILE := Vector2i(32,16)
const SOURCE_PERCENT := 0.009999999776482582 # float at 59AC28
# 47DEF1 uses 11-degree buckets and selects the diagonal table for 30..60
# degrees in each quadrant. Both tables contain native keypad directions.
const AXIAL := [6,6,6,3,3,2,2,2,2,2,2,1,1,4,4,4,4,4,4,7,7,8,8,8,8,8,8,9,9,6,6,6,6,6]
const DIAGONAL := [6,3,3,3,3,3,3,2,2,1,1,1,1,1,1,4,4,7,7,7,7,7,7,8,8,9,9,9,9,9,9,6,6,6]
const DIRECTIONS := ["","SW","S","SE","W","","E","NW","N","NE"]
var regions:=Regions.new()
var orders:Dictionary={}
var pending_steps:Array[int]=[]
var ground_order_version: int
var check_entered_waypoints := false
var keep_coarse_replacement := false

func _init(version_override := 0):
	ground_order_version=version_override

func _version(s) -> int:
	return ground_order_version if ground_order_version else int(s.departure.get("native_movement_version",0))

## Original 438BA0 extends a straight patrol until terrain or occupancy stops it.
static func patrol_goal(s,unit:Dictionary,step:Vector2i) -> Vector2i:
	var last:Vector2i=unit.cell
	if step==Vector2i.ZERO:return last
	if absi(step.x)>1 or absi(step.y)>1:return last
	var next:=last+step
	while s.walkable(next,unit.movement_type) and s.at_cell(next).is_empty():
		last=next
		next+=step
	return last

func plan(s,unit:Dictionary,goal:Vector2i,blocked:Dictionary,primary:Array=[],straight_local:=false) -> Dictionary:
	var version := _version(s)
	var terrain:Array=s.catalog.passability[unit.movement_type]
	var occupied:=blocked.duplicate()
	for other in s.units:
		if other.instance_id!=unit.instance_id and other.limits.hp>0:occupied[other.cell]=true
	var goals:Array=primary if not primary.is_empty() else regions.goals(unit.cell,goal,unit.movement_type,terrain)
	if goals.is_empty():goals.append(goal)
	var current:Vector2i=unit.cell
	var path:Array[Vector2i]=[]
	var switches:Dictionary={}
	var segment_facings:Dictionary={}
	var local_ends:Dictionary={}
	var transitions:Dictionary={}
	var leg_goals:Dictionary={}
	for i in goals.size():
		var segments:Array[Vector2i]=[]
		# 47D570 tests the direct local segment before invoking the fine search.
		if straight_local or (version>=10 and Fine._clear(Fine.raster(current,goals[i]),terrain,s.field_width,occupied)):
			segments.append(goals[i])
		else:
			segments=Fine.find(terrain,s.field_width,s.field_height,current,goals[i],occupied,true)
		if segments.is_empty() and current!=goals[i]:return {}
		for j in segments.size():
			var final_segment:bool=j==segments.size()-1 and i+1<goals.size()
			var check_occupied:bool=version>=58 and unit.side>=4 and occupied.has(goals[i])
			if final_segment and current.distance_squared_to(goals[i])<9 and not check_occupied:
				switches[path.size()]=3
				break
			if version>=41 and current!=segments[j]:
				var delta:=segments[j]-current
				var degrees:=int(fposmod(rad_to_deg(atan2(delta.y,delta.x)),360.0))
				var table:=DIAGONAL if degrees%90 in range(30,61) else AXIAL
				segment_facings[path.size()]=DIRECTIONS[table[degrees/11]]
			for cell in Fine.raster(current,segments[j]):
				if check_occupied and cell==goals[i]:local_ends[path.size()]=goals.slice(i+1)
				current=cell
				path.append(cell)
				if final_segment and cell.distance_squared_to(goals[i])<9 and (not check_occupied or cell==goals[i]):
					switches[path.size()]=2
					break
		if version>=65 and not path.is_empty():
			leg_goals[path.size()]=goals.slice(i)
		if version>=61 and i+1<goals.size() and not path.is_empty():
			transitions[path.size()]=goals.slice(i+1)

	return {"path":path,"length":path.size(),"switches":switches,"segment_facings":segment_facings,"local_ends":local_ends,"transitions":transitions,"leg_goals":leg_goals,"delay":3}

# 438D00 emits the last passable cell of the same integer ray used by 4388E0.
# Its caller passes zero for the occupancy test at this point.
func _walkable_prefix(s, unit: Dictionary, goal: Vector2i) -> Vector2i:
	var last:Vector2i=unit.cell
	for cell in Fine.raster(last,goal):
		if not s.walkable(cell,unit.movement_type):break
		last=cell
	return last

func blocked_plan(s, unit: Dictionary, click: Vector2i) -> Dictionary:
	var legs:=regions.goals(unit.cell,click,unit.movement_type,s.catalog.passability[unit.movement_type])
	if legs.is_empty():
		if not regions.same_region(unit.cell,click,unit.movement_type):return {}
		var end:=_walkable_prefix(s,unit,click)
		legs.append(click if end==unit.cell else end)
	var order:=_ground_leg(s,unit,legs)
	if order.is_empty():return {}
	order.publish_delay=1
	order.requested_cell=click
	return order

func _ground_leg(s, unit: Dictionary, legs: Array) -> Dictionary:
	var goal:Vector2i=legs.front()
	var end:=goal if s.walkable(goal,unit.movement_type) else _walkable_prefix(s,unit,goal)
	var result:=plan(s,unit,end,s._blocked(unit.instance_id),[end],end!=goal)
	if result.is_empty():return {}
	result.requested_cell=goal
	_ground_packet(result,goal,legs.slice(1))
	return result

func _ground_packet(order: Dictionary, goal: Vector2i, remaining: Array) -> void:
	order.ground_legs=remaining
	order.ground_goal=goal
	order.last_segment=0 if order.segment_facings.is_empty() else order.segment_facings.keys().max()

# The native slot loop moves a student before a later summon reads the position.
# Preview only the clocks up to that search, without consuming the live path.
func position_at_search(s,unit:Dictionary,clocks:int) -> Vector2i:
	var id:int=unit.instance_id
	var order:Dictionary=orders.get(id,{})
	if order.is_empty() or order.has("period") or unit.get("heavy_hit_active",false) or not is_same(order.path,unit.path):
		return s.map44_attack._fixed_position(unit)
	var preview:=unit.duplicate()
	preview.path=unit.path.duplicate()
	var preview_order:=order.duplicate()
	preview_order.path=preview.path
	var preview_orders:Dictionary={}
	preview_orders[id]=preview_order
	_advance(s,preview,preview_orders,clocks)
	return s.map44_attack._fixed_position(preview)

func _occupied(s) -> Dictionary:
	var occupied:Dictionary={}
	for other in s.units:
		if other.limits.hp>0 and not s._inactive_student(other):occupied[other.cell]=true
	return occupied

func _other_at(s, cell:Vector2i, id:int) -> bool:
	for other in s.units:
		if other.instance_id!=id and other.cell==cell and other.limits.hp>0 and other.source_state==1:
			return true
	return false

func _replacement_ground_order(s, unit: Dictionary, order: Dictionary) -> Dictionary:
	var occupied:=_occupied(s)
	# 470840 uses +4CC, the active work request following 47D830.
	var requested:Vector2i=order.get("requested_cell",unit.destination)
	var free:Vector2i=s._select_free_cell(requested,31,unit.movement_type,occupied)
	if free==Vector2i(-1,-1):return {}
	var replacement:=plan(s,unit,free,occupied)
	if replacement.is_empty() or replacement.path.is_empty() or replacement.path.back()!=free:return {}
	if order.has("patrol_timing"):
		replacement.patrol_timing=order.patrol_timing
		replacement.walked=order.walked
		replacement.delay+=30
		if order.has("roaming"):
			# A blocked last waypoint resumes from phase 4 (476B40)
			# after its wait, skipping the first two setup clocks.
			replacement.roaming=true
			replacement.delay=31
	if keep_coarse_replacement and not order.get("ground_legs",[]).is_empty():
		# 470840 changes the working goal, leaving the coarse packet intact.
		_ground_packet(replacement,free,order.ground_legs)
	replacement.requested_cell=requested
	unit.path=replacement.path
	unit.destination=free
	return replacement

func advance(s,unit:Dictionary) -> bool:
	var version := _version(s)
	if version>=82 and orders.get(unit.instance_id,{}).has("pursuit"):
		for phase in s.phases.values():
			if phase.target!=unit.instance_id or phase.stage!="cast" or phase.deadline>s.frame:continue
			if phase.get("notified_release_clock",-1)!=s.elapsed-1:continue
			if _advance(s,unit,orders,1):
				pending_steps.append(unit.instance_id)
				return true
			return false
	return _advance(s,unit,orders,2)

func finish_steps(s) -> void:
	for id in pending_steps:
		var unit:Dictionary=s.find_unit(id)
		if unit.limits.hp>0 and not unit.get("heavy_hit_active",false):
			_advance(s,unit,orders,1)
	pending_steps.clear()

func _advance(s,unit:Dictionary,active_orders:Dictionary,clocks:int) -> bool:
	var version := _version(s)
	var id:int=unit.instance_id
	var order:Dictionary=active_orders.get(id,{})
	if order.is_empty():return false
	if not is_same(order.path,unit.path):
		active_orders.erase(id)
		return false
	var fixed:Vector2i=unit.get("native_pixel_fp",(unit.cell*TILE+TILE/2)*65536)
	for count in clocks:
		if order.get("rest",0)>0:
			order.rest-=1
			continue
		# 47DBD0 returns 4 on an intermediate cell. 476680 calls 47DA30
		# on that same clock. 47DEC0 moves only on the following clock.
		if order.has("ground_legs"):
			if order.delay==order.get("publish_delay",-1):
				unit.destination=order.ground_goal
				order.requested_cell=order.ground_goal
				order.erase("publish_delay")
			# 47DBD0 tests distance on the last local segment before trying
			# another tile. 47D830 publishes the next coarse entry one tick later.
			if not order.ground_legs.is_empty() and order.get("checked_cursor",-1)>=order.last_segment and unit.cell.distance_squared_to(order.ground_goal)<9:
				var next_leg:=_ground_leg(s,unit,order.ground_legs)
				if next_leg.is_empty():
					unit.path.clear()
					break
				next_leg.requested_cell=order.requested_cell
				next_leg.delay=2
				next_leg.publish_delay=2
				unit.path=next_leg.path
				order=next_leg
				active_orders[id]=order
				continue
		var waypoint_check := false
		if order.delay>0:
			order.delay-=1
			waypoint_check=check_entered_waypoints and order.delay==0 and unit.controllable and order.has("requested_cell")
			if order.has("roaming") and order.delay==0:waypoint_check=true
			if not waypoint_check:continue
		var goals:Array=[]
		if order.has("detour_goal"):
			goals=[order.detour_goal]
			goals.append_array(order.remaining_goals)
		elif order.has("pursuit"):
			goals=order.get("transitions",{}).get(order.length-unit.path.size(),[])
		if not goals.is_empty():
			# 476680 evaluates the next local packet against current occupants.
			var detour:=plan(s,unit,goals[0],_occupied(s),goals)
			if detour.is_empty() or detour.path.is_empty():
				order.delay=30
				continue
			for key in ["period","walked","rest"]:detour[key]=order[key]
			if order.has("pursuit"):detour.pursuit=order.pursuit
			if order.has("detour_goal") and order.has("reroute_seed"):
				detour.reroute_seed=order.reroute_seed
			# A delayed detour installs its first waypoint one clock before movement.
			var installing_detour:bool=version>=74 and order.has("detour_goal")
			detour.delay=0
			unit.path=detour.path
			active_orders[id]=detour
			order=detour
			if installing_detour:continue
		if unit.path.is_empty():
			# No ray prefix at all: 47D479 only reallocates a stacked foot.
			if order.has("ground_goal") and not s.walkable(order.ground_goal,unit.movement_type) and _other_at(s,unit.cell,id) and is_same(active_orders,orders):
				var replacement:=_replacement_ground_order(s,unit,order)
				if not replacement.is_empty():
					order=replacement
					active_orders[id]=order
					continue
			break
		var next:Vector2i=unit.path[0]
		# 47DA30 checks both the upcoming cell and the current goal. If
		# another unit occupies both queries, 470840 / 43D660 chooses a
		# walkable free cell around the requested destination (radius 31).
		var remaining:=next*TILE+TILE/2-fixed/65536
		var ground_order:bool=ground_order_version!=0 or order.has("requested_cell")
		if ground_order:
			var cursor: int=order.length-unit.path.size()
			var first_step: bool=order.get("checked_cursor",-1)!=cursor
			var arrived: bool=unit.path.size()==1 and unit.cell==next and absi(remaining.x)<=2 and absi(remaining.y)<=2
			order.checked_cursor=cursor
			var occupied_step:bool=(first_step or arrived) and _other_at(s,next,id) and _other_at(s,unit.destination,id)
			var clipped_end:bool=arrived and order.has("ground_legs") and next!=order.ground_goal
			if clipped_end and _walkable_prefix(s,unit,order.ground_goal)!=unit.cell:
				# The next local packet starts its raster at the new foot cell.
				var leg:=_ground_leg(s,unit,[order.ground_goal])
				if not leg.is_empty():
					unit.path=leg.path
					order=leg
					active_orders[id]=order
					continue
			# 47D210 also calls 470840 when a clipped ray cannot advance and
			# two active slots share the current tile.
			if occupied_step or (clipped_end and _other_at(s,unit.cell,id)):
				# MAP44 sight previews at most two clocks. Installing a replacement
				# waits three clocks and consumes a placement only in the live slot.
				if not is_same(active_orders,orders):break
				var replacement:=_replacement_ground_order(s,unit,order)
				if replacement.is_empty():
					unit.path.clear()
					break
				order=replacement
				active_orders[id]=order
				continue
			if waypoint_check:continue
			if arrived:
				unit.path.pop_front()
				break
		if order.has("pursuit") and (version<65 or order.get("checked_cursor",-1)!=order.length-unit.path.size()):
			var cursor:int=order.length-unit.path.size()
			order.checked_cursor=cursor
			var current_goals:Array=[]
			if order.get("local_ends",{}).has(cursor):
				current_goals=[next]
				current_goals.append_array(order.local_ends[cursor])
			elif version>=65 and not s.at_cell(next).is_empty():
				for end in order.leg_goals:
					if end>cursor:
						current_goals=order.leg_goals[end]
						break
			if not current_goals.is_empty():
				var occupied:=_occupied(s)
				if occupied.has(next) and occupied.has(current_goals[0]):
					var point:Vector2i=s._select_free_cell(current_goals[0],31,unit.movement_type,occupied)
					if point!=Vector2i(-1,-1):
						order.reroute_seed=current_goals[0]
						order.remaining_goals=current_goals.slice(1)
						order.detour_goal=point
						order.delay=30
						continue
		if not s.walkable(next,unit.movement_type) or s._blocked(id).has(next):
			var replacement:=plan(s,unit,unit.destination,s._blocked(id))
			if replacement.is_empty() or replacement.path.is_empty() or replacement.path.back()!=unit.destination:
				unit.path.clear()
				break
			if order.has("requested_cell"):replacement.requested_cell=order.requested_cell
			order=replacement
			active_orders[id]=order
			unit.path=order.path
			continue
		if version>=22 and order.has("period") and unit.path.size()==1 and unit.cell==next and absi(remaining.x)<=2 and absi(remaining.y)<=2:
			# The terminal movement phase exits before applying another pixel step.
			unit.path.pop_front()
			active_orders.erase(id)
			unit.native_pixel_fp=fixed
			if unit.target<0:s.opening_patrol.due[id]=s.elapsed-1+count+2
			return true
		var mode:int=0 if unit.movement_type==4 else unit.movement_type
		var rate:int=s.January.terrain_rates[s.catalog.cells[unit.cell.y*s.field_width+unit.cell.x][0]][mode]
		var speed:float=unit.combat.movement_rate*(rate if rate else 50)/10000.0
		var direction:=Vector2(remaining).normalized()
		var vx:=direction.x*speed
		var vy:=direction.y*speed
		if version>=37:
			# 470250 stores speed, angle, direction and scaled components as floats.
			if order.has("roaming"):
				# 470397 rounds the actor component before scaling it by terrain.
				var base := PackedFloat32Array([unit.combat.movement_rate*SOURCE_PERCENT])[0]
				speed=PackedFloat32Array([base*(rate if rate else 50)*SOURCE_PERCENT])[0]
			else:
				speed=PackedFloat32Array([unit.combat.movement_rate*(rate if rate else 50)*SOURCE_PERCENT*SOURCE_PERCENT])[0]
			var angle:float=PackedFloat32Array([atan2(remaining.y,remaining.x)])[0]
			var velocity:=Vector2(cos(angle),sin(angle))*speed
			vx=velocity.x
			vy=velocity.y
		var dx:=int(minf(absf(remaining.x),vx)*65536)
		var dy:=int(minf(absf(remaining.y),vy)*65536)/2
		var step:=Vector2i(dx,dy)
		if order.has("ground_legs"):
			# 47DEC0 subtracts the mover from occupancy, then 47E320 returns
			# the first active slot in the tile, which can be the mover itself.
			if _other_at(s,next,id):
				var occupant:Dictionary=s.at_cell(next)
				if not occupant.is_empty() and occupant.side==unit.side and unit.combat.movement_rate<=occupant.combat.movement_rate:step=step/2
		else:
			for other in s.units:
				if other.instance_id!=id and other.cell==next and other.side==unit.side and unit.combat.movement_rate<=other.combat.movement_rate:
					# 47E320 keeps an active work slot during the first wave's action 13.
					if other.limits.hp<=0 and not (version>=79 and s.Map44Patrol.FIRST_WAVE_PERIODS.has(other.instance_id) and other.dead_at>=0 and s.frame-other.dead_at<50):
						continue
					step=step/2
					break
		fixed+=step
		var timing:Vector2i=order.get("period",order.get("patrol_timing",Vector2i.ZERO))
		if timing.x>0 and step!=Vector2i.ZERO:
			order.walked+=1
			if order.walked>=timing.x:
				order.walked=0
				order.rest=timing.y
		unit.from_cell=unit.cell
		unit.cell=fixed/65536/TILE
		unit.move_started_frame=s.frame
		# 470250 leaves +4EC pointing from the segment start cell to its end cell.
		# Patrol rays run in exactly one of the eight keypad directions.
		var facing:Vector2i=order.get("patrol_facing",step.sign())
		if facing!=Vector2i.ZERO:
			unit.facing=("S" if facing.y>0 else "N" if facing.y<0 else "")+("E" if facing.x>0 else "W" if facing.x<0 else "")
			if order.has("segment_facings"):
				var index:int=order.length-unit.path.size()
				if order.segment_facings.has(index):order.segment_facing=order.segment_facings[index]
				if order.has("segment_facing"):unit.facing=order.segment_facing
			s._visual(unit,"move")
		var legacy_end:bool=version<22 or not order.has("period")
		if unit.cell==next and (unit.path.size()>1 or (not ground_order and legacy_end and absi(remaining.x)<=2 and absi(remaining.y)<=2)):
			unit.path.pop_front()
			var cursor:int=order.length-unit.path.size()
			order.delay=0 if order.has("pursuit") and order.get("local_ends",{}).has(cursor) else 1+int(order.switches.get(cursor,0))
			if version>=77 and order.has("period") and not order.has("pursuit") and unit.path.size()==1 and not s.at_cell(unit.destination).is_empty():
				var free:Vector2i=s._select_free_cell(unit.destination,31,unit.movement_type,_occupied(s))
				if free!=Vector2i(-1,-1):
					order.detour_goal=free
					order.remaining_goals=[]
					order.delay=30
					unit.destination=free
			if order.has("pursuit") and version>=65 and order.transitions.has(cursor) and not unit.path.is_empty():
				var leg:Array=order.leg_goals[cursor]
				if unit.path[0]==leg[0] and not s.at_cell(leg[0]).is_empty():
					# 47E02A checks the last occupied tile before advancing the region.
					var seed:Vector2i=order.get("reroute_seed",leg[0])
					var free:Vector2i=s._select_free_cell(seed,31,unit.movement_type,_occupied(s))
					if free!=Vector2i(-1,-1):
						order.reroute_seed=seed
						order.detour_goal=free
						order.remaining_goals=leg.slice(1)
						order.delay=30
	unit.native_pixel_fp=fixed
	if unit.path.is_empty():
		active_orders.erase(id)
		if order.has("period") and version>=17 and unit.target<0 and unit.cell==unit.destination:
			s.opening_patrol.due[id]=s.elapsed+1
	return true
