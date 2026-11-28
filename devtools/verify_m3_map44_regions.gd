extends SceneTree
## Compare MAP44's graph route with the original unit's changing long-range target.
const Regions := preload("res://sim/school_region_route.gd")
const SHA := "215a6de8c40c73b1fe06d8c05b10a65ffc2f276d92c47554771b2c4e942602ec"

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=args[1]:
		quit(2)
		return
	var sample=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if sample.exported_school_sha256!=SHA or sample.scene!=44 or sample.role!=28 or sample.slot!=0:
		quit(2)
		return
	var regions:=Regions.new()
	if not regions.load_map44():
		quit(2)
		return
	var terrain:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/school_winter_44/catalog.json")).scenes["44"]
	var route:=regions.goals(Vector2i(63,60),Vector2i(68,115),0,terrain.passability[0])
	var observed:Array[Vector2i]=[]
	for row in sample.rows:
		var point:=Vector2i(int(row[6])/32,int(row[7])/16)
		if point==Vector2i.ZERO:continue
		if observed.is_empty() or observed.back()!=point:observed.append(point)
	print("MAP44 original ",observed," graph ",route)
	quit(0 if observed.size()>=5 and route.slice(0,observed.size())==observed else 1)
