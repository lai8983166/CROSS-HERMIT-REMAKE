extends RefCounted
## 44EA80 region-graph search and 44F1E0 line-of-sight compression.
const Fine := preload("res://sim/school_january_path.gd")
const MAP44_SHA := "b28e90883d1bceafcc4843c81148910926269ba5a10f06a9e593a49a9c603084"
var data := PackedByteArray()
var width := 96
var height := 144

func load_map44() -> bool:
	if not data.is_empty():return true
	var resource = JSON.parse_string(FileAccess.get_file_as_string("res://data/school_map44_regions.json"))
	if not resource is Dictionary or resource.get("original_bytes")!=275880 or resource.get("original_sha256")!=MAP44_SHA:return false
	var raw:=Marshalls.base64_to_raw(resource.deflate).decompress(275880,FileAccess.COMPRESSION_DEFLATE)
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	if raw.size()!=275880 or digest.finish().hex_encode()!=MAP44_SHA:return false
	data=raw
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
