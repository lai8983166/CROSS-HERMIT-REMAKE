extends SceneTree
const J:=preload("res://sim/school_january_dungeon.gd")
const T:=preload("res://sim/tests/test_school_january_dungeon.gd")
func v(x)->Vector2i:return Vector2i(x[0],x[1])
func _initialize():
	var rows=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var failures=0
	for r in rows[0]:
		var grid=[];var width:int=r[1][0].size()
		for line in r[1]:grid.append_array(line)
		var blocked:={}
		for p in r[2]:blocked[v(p)]=true
		var actual=J.Path.find(grid,width,r[1].size(),v(r[3]),v(r[4]),blocked)
		var expected=[]
		var cur=v(r[3])
		for w in r[5]:
			expected.append_array(J.Path.raster(cur,v(w)))
			cur=v(w)
		if actual!=expected:
			printerr(r[0]," path mismatch")
			failures+=1
	J.load_movement()
	var terrain:=0
	while J.terrain_rates[terrain][0]!=100:terrain+=1
	for r in rows[1]:
		var f=T.Field.new();f.field_width=7
		var grid:Array=[];grid.resize(49);grid.fill([terrain]);f.catalog={"cells":grid}
		var u={"cell":v(r[1]),"movement_type":0,"combat":{"movement_rate":500},"path":J.Path.raster(v(r[1]),v(r[2])),"instance_id":1,"side":0,"limits":{"hp":1}}
		f.units=[u]
		var tick=0
		while not u.path.is_empty() and tick<48:
			tick+=1
			if J.projected_movement_due(f,u):u.cell=u.path.pop_front()
			if tick<=2 and u.native_pixel_fp!=v(r[4][tick-1]):
				printerr(r[0]," pulse ",tick," position ",u.native_pixel_fp," expected ",r[4][tick-1])
				failures+=1
		if tick!=ceili(r[3]/2.0):
			printerr(r[0]," ticks ",tick," expected ",ceili(r[3]/2.0))
			failures+=1
	print("Original x86 ",rows[0].size()," path cases and ",rows[1].size()," headings, differences ",failures)
	quit(1 if failures else 0)