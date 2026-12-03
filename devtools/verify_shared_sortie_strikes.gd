extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var s=view.session
	var enemy:=approach_enemy()
	if not check(not enemy.is_empty(),"approach"):return
	print("target ",enemy.cell," member ",s.find_unit(4).cell)
	select_role(4)
	click(view.mini_point(enemy.cell))
	click(hit_point(enemy),MOUSE_BUTTON_RIGHT)
	var last:=""
	var releases:Array[int]=[]
	var recoveries:Array[int]=[]
	var actor:=view.session.find_unit(4)
	for i in 400:
		ticks(1)
		var phase:Dictionary=s.phases.get(4,{})
		if last==phase.get("stage",""):continue
		last=phase.get("stage","")
		if last=="attack":
			check(actor.visual=="attack","bow pose")
			releases.append(s.elapsed)
		elif last=="recover":
			check(actor.visual=="recover","recovery pose")
			recoveries.append(s.elapsed)
		if recoveries.size()==2:break
	if not check(recoveries.size()==2,"two consecutive bow attacks"):return
	for i in 2:check(recoveries[i]-releases[i]==12,"original bow phase 22")
	check(releases[1]-recoveries[0]==104,"100 recovery clocks and action transitions without interruption")
	print("MAP",s.scene_id," bow releases ",releases," recoveries ",recoveries)
