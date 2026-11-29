extends RefCounted
## Opening 476250 idle decisions and the first 4771D0 patrol, in controller slot order.
const Rolls := preload("res://sim/school_native_battle_rng.gd")
const Move := preload("res://sim/school_map44_move.gd")
# MAP44 opening roaming templates, +18h moving ticks and +1Ch resting ticks.
const PERIODS := {1131:Vector2i(280,45),1132:Vector2i(240,45),1133:Vector2i(300,45),
	1135:Vector2i(70,60),1136:Vector2i(60,60),1137:Vector2i(30,60),1138:Vector2i(50,60),
	1139:Vector2i(60,60),1141:Vector2i(70,60),1142:Vector2i(60,60),1143:Vector2i(30,60),
	1144:Vector2i(50,60),1145:Vector2i(60,60)}
var rolls:=Rolls.new()
var ordered:Array=[]
var waiting:Dictionary={}
var due:Dictionary={}

func advance(s) -> void:
	if s.elapsed==0:
		for unit in s.units:
			if unit.controllable or unit.source_state!=1 or unit.character_id in range(411,415):continue
			ordered.append(unit.instance_id)
			waiting[unit.instance_id]=true
		ordered.sort()
	if waiting.is_empty() and due.is_empty():return
	for clock in range(s.elapsed+1,s.elapsed+3):
		if clock<=1:continue
		for id in ordered:
			if due.get(id,-1)==clock:
				due.erase(id)
				var mover:Dictionary=s.find_unit(id)
				# All opening patrols face south (keypad 2).
				var direction:Vector2i=[Vector2i(-1,1),Vector2i(1,1),Vector2i.UP][rolls.randi()%3]
				var goal:=Move.patrol_goal(s,mover,direction)
				if goal!=mover.cell:
					var path:=Move.Fine.raster(mover.cell,goal)
					s.map44_movement.orders[id]={"path":path,"length":path.size(),"switches":{},"delay":3,
						"period":PERIODS[id],"walked":0,"rest":0}
					mover.path=path
					mover.destination=goal
			if not waiting.has(id):continue
			var unit:Dictionary=s.find_unit(id)
			var threshold:int=60 if unit.side<4 else 30+20*(rolls.randi()%10)
			if clock-1>threshold:
				waiting.erase(id)
				if PERIODS.has(id):due[id]=clock+2
