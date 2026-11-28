extends RefCounted
## Original 437E40 search and 438610 waypoint compression.
const DIRECTIONS := [Vector2i.UP,Vector2i(1,-1),Vector2i.RIGHT,Vector2i(1,1),Vector2i.DOWN,Vector2i(-1,1),Vector2i.LEFT,Vector2i(-1,-1)]

static func raster(a: Vector2i,b: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i]=[]
	var extent: Vector2i=(b-a).abs()
	var direction: Vector2i=(b-a).sign()
	var error:=0
	var cell:=a
	for i in maxi(extent.x,extent.y):
		if extent.x<extent.y:
			cell.y+=direction.y
			error+=extent.x
			if error>=extent.y:
				cell.x+=direction.x
				error-=extent.y
		else:
			cell.x+=direction.x
			error+=extent.y
			if error>=extent.x:
				cell.y+=direction.y
				error-=extent.x
		cells.append(cell)
	return cells

static func _clear(cells: Array[Vector2i], terrain: Array, width: int, blocked: Dictionary) -> bool:
	for cell in cells:
		if terrain[cell.y*width+cell.x]==0 or blocked.has(cell):return false
	return true

static func _compress(chain: Array[Vector2i], terrain: Array, width: int, blocked: Dictionary, endpoints_only: bool) -> Array[Vector2i]:
	var result: Array[Vector2i]=[]
	var origin:=0
	for segment in 100:
		if origin+1>=chain.size():break
		var best:=origin+1
		for i in range(best,chain.size()):
			if not _clear(raster(chain[origin],chain[i]),terrain,width,blocked):break
			best=i
		if endpoints_only:result.append(chain[best])
		else:result.append_array(raster(chain[origin],chain[best]))
		origin=best
	return result

static func find(terrain: Array,width: int,height: int,start: Vector2i,goal: Vector2i,blocked: Dictionary,endpoints_only:=false) -> Array[Vector2i]:
	if start==goal or goal.x<0 or goal.y<0 or goal.x>=width or goal.y>=height:return []
	if terrain[goal.y*width+goal.x]==0:return raster(start,goal)
	var cells:=width*height
	var cost:=PackedInt32Array();cost.resize(cells);cost.fill(2147483647)
	var parent:=PackedInt32Array();parent.resize(cells);parent.fill(-1)
	var scores:=PackedInt32Array();scores.resize(cells)
	var in_queue:=PackedByteArray();in_queue.resize(cells)
	var first:=start.y*width+start.x
	var last:=goal.y*width+goal.x
	var queue: Array[int]=[first]
	cost[first]=0
	in_queue[first]=1
	for expanded in 1001:
		if queue.is_empty():break
		var current:=int(queue.pop_back())
		in_queue[current]=0
		if current==last:
			var chain: Array[Vector2i]=[]
			while current>=0:
				chain.append(Vector2i(current%width,current/width))
				current=parent[current]
			chain.reverse()
			return _compress(chain,terrain,width,blocked,endpoints_only)
		var position:=Vector2i(current%width,current/width)
		for direction: Vector2i in DIRECTIONS:
			var next:=position+direction
			if next.x<0 or next.y<0 or next.x>=width or next.y>=height:continue
			var index:=next.y*width+next.x
			if index==parent[current]:continue
			var step:=direction.length_squared()
			if index!=last:
				if terrain[index]==0:step=3600
				if blocked.has(next):step=100
			var candidate:=cost[current]+step
			if candidate>=cost[index]:continue
			if in_queue[index]:queue.erase(index)
			parent[index]=current
			cost[index]=candidate
			scores[index]=candidate+next.distance_squared_to(goal)
			var lo:=0
			var hi:=queue.size()
			while lo<hi:
				var mid: int=(lo+hi)/2
				if scores[queue[mid]]<scores[index]:hi=mid
				else:lo=mid+1
			queue.insert(lo,index)
			in_queue[index]=1
	return []