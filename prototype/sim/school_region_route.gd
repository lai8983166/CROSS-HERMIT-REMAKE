extends RefCounted
## 44EA80 region-graph search and 44F1E0 line-of-sight compression.
const Fine := preload("res://sim/school_january_path.gd")
const MAP44_SHA := "b28e90883d1bceafcc4843c81148910926269ba5a10f06a9e593a49a9c603084"
const MAP01_SHA := "be10b1e29574a1aa1bcbd3233d1dc759a24f1b0010c69e9211d20fc0ceb334e3"
var data := PackedByteArray()
var width := 96
var height := 144

func load_map44() -> bool:
	return _load_graph("res://data/school_map44_regions.json",275880,MAP44_SHA,Vector2i(96,144))

func load_map01() -> bool:
	return _load_graph("res://data/school_map01_regions.json",83016,MAP01_SHA,Vector2i(64,96))

func _load_graph(path:String, length:int, expected:String, dimensions:Vector2i) -> bool:
	if not data.is_empty() and Vector2i(width,height)==dimensions:return true
	var resource = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not resource is Dictionary or resource.get("original_bytes")!=length or resource.get("original_sha256")!=expected:return false
	var raw:=Marshalls.base64_to_raw(resource.deflate).decompress(length,FileAccess.COMPRESSION_DEFLATE)
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	if raw.size()!=length or digest.finish().hex_encode()!=expected:return false
	data=raw
	width=dimensions.x
	height=dimensions.y
	return true

func _node(graph:int,id:int) -> int:
	return graph+data.decode_u32(graph+24+4*id)

func _center(graph:int,id:int) -> Vector2i:
	var offset:=_node(graph,id)
	return Vector2i(data[offset],data[offset+1])

func goals(start:Vector2i,goal:Vector2i,mode:int,terrain:Array) -> Array[Vector2i]:
	if data.is_empty() or mode<0 or mode>3 or terrain.size()!=width*height:return []
	var bounds:=Rect2i(0,0,width,height)
	if not bounds.has_point(start) or not bounds.has_point(goal):return []
	var graph:=data.decode_u32(8+4*mode)
	var index:=data.decode_u32(24+4*mode)
	var first:=data.decode_u16(index+2*(start.y*width+start.x))
	var last:=data.decode_u16(index+2*(goal.y*width+goal.x))
	var count:=data.decode_u32(graph+20)
	if first==last or first>=count or last>=count:return []
	var target:=_center(graph,last)
	var queue:Array[int]=[first]
	var costs:={first:0}
	var parents:={first:-1}
	var scores:={}
	while not queue.is_empty():
		var id:int=queue.pop_front()
		if id==last:
			var chain:Array[Vector2i]=[goal]
			while id>=0 and chain.size()<100:
				chain.append(_center(graph,id))
				id=parents[id]
			if id<0:chain.append(start)
			return _compress(chain,terrain)
		var node:=_node(graph,id)
		var center:=_center(graph,id)
		for edge in data.decode_u16(node+2):
			var offset:=node+4+12*edge
			var other:=data.decode_u16(offset)
			var pos:=_center(graph,other)
			if pos==center or (parents[id]>=0 and pos==_center(graph,parents[id])):continue
			var cost:int=costs[id]+data.decode_s32(offset+8)
			if costs.has(other) and cost>=costs[other]:continue
			queue.erase(other)
			costs[other]=cost
			parents[other]=id
			var score:=cost+pos.distance_squared_to(target)
			scores[other]=score
			var at:=0
			while at<queue.size() and scores[queue[at]]<score:at+=1
			queue.insert(at,other)
	return []

func _compress(chain:Array[Vector2i],terrain:Array) -> Array[Vector2i]:
	var result:Array[Vector2i]=[]
	var end:=chain.size()-1
	var limit:=end
	var current:=chain[end]
	var scan:=0
	while limit>=0:
		var target:=chain[scan]
		if Fine._clear(Fine.raster(current,target),terrain,width,{}):
			result.append(target)
			if scan==0:return result
			current=target
			limit=scan
			scan=0
		else:
			scan+=1
			if scan!=limit:continue
			if limit!=end:result.append(current)
			limit-=1
			if limit<0:return []
			current=chain[limit]
			scan=0
	return []
