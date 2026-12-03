extends "verify_shared_sortie_flinch.gd"
## Original timedLater work slot 0, signed fixed-point pair at +2EC.
const FEET := {
	2076:Vector2i(93238923,67268585),2078:Vector2i(92475191,67362376),
	2080:Vector2i(90943435,67540922),2084:Vector2i(88892012,67758577),
	2090:Vector2i(87862888,67833799),2100:Vector2i(87991673,67833799)}

func exercise(_handoff: Dictionary) -> void:
	var s=view.session
	if s.scene_id!=2:return
	var u: Dictionary=s.find_unit(3)
	var voices: Array=[]
	s.unit_voice_event.connect(func(actor,slot):
		if actor.instance_id==3 and slot==109:voices.append(slot))
	var skin: Dictionary=s.catalog.skins[u.skin_key]
	while s.elapsed<2190 and s._ending_phase=="active":
		if s.elapsed==122:
			for id in [3,4,9]:check(s.command_move(id,Vector2i(32,118)),"March")
		s.tick()
		var t: int=s.elapsed
		if FEET.has(t):check(u.native_pixel_fp==FEET[t],"Knockback foot at %d"%t)
		if t==2080:
			if not check(u.get("flinch_heavy",false) and u.flinch_action==8 and u.cell==Vector2i(43,64),"Heavy hit"):return
			if DisplayServer.get_name()!="headless":await verify_window(u)
		if t==2138:
			var pose:=view.field.flinch_pose(u,skin,t)
			check(pose.get("action")=="basic_recover" and pose.ticks==0,"Heavy recovery")
		if t==2166:check(u.cell==Vector2i(41,64) and u.heavy_hit_active,"Still recovering")
	check(voices.size()==1,"One heavy voice request")
	check(s.elapsed==2190 and u.visual=="move" and u.destination==Vector2i(32,118) and u.cell.y>64,"Resume the original march")
	print("MAP02 heavy hit, six original feet, recovery and resumed march ",u.cell)
