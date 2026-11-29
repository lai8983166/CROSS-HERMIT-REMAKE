extends SceneTree
const Motion := preload("res://sim/school_heavy_hit_motion.gd")
func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!="5875349e8859da9d650145deeae52855f8e66be4789cfb034d56dea92049af6b":
		quit(2)
		return
	var src=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var hit:=0
	var exact:=0
	var prior:=0
	var total:=0
	var start:=Vector2i.ZERO
	var attacker:=Vector2i.ZERO
	for r in src.rows:
		if int(r[23])!=9 or int(r[26])!=1:continue
		var t:=int(r[27])
		if t==1:
			start=Vector2i(r[4],r[5])
			attacker=Vector2i(r[21],r[22])
			hit+=1
		var pos:=start
		var prev:=start
		for i in range(1,t):
			prev=pos
			pos=Motion.next_position(pos,attacker,i)
		var actual:=Vector2i(r[4],r[5])
		total+=1
		if actual==pos:exact+=1
		elif actual==prev and int(r[0]) in [2682,2870]:prior+=1
	print([hit,total,exact,prior])
	quit(0 if [hit,total,exact,prior]==[2,121,119,2] else 1)
