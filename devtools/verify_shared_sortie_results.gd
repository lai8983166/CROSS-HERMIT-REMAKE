extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var s=view.session
	var field=view.field
	var enemy:=approach_enemy()
	if not check(not enemy.is_empty(),"visible target"):return
	click(view.mini_point(enemy.cell))
	motion(Vector2(710,400))
	# Exercise the same combat event producer for a hit and a miss.
	var opponent:=enemy
	for damage in [16,-1,15]:
		var attacker:Dictionary=s.find_unit(4)
		if damage==15:
			enemy=attacker
			attacker=opponent
			click(view.mini_point(enemy.cell))
			motion(Vector2(710,400))
		var before:int=enemy.limits.hp
		s._apply_damage(attacker,enemy,damage)
		check(enemy.limits.hp==before-maxi(0,damage),"HP")
		var lifetime:=41 if damage<0 else 48
		check(not field.result_pose(damage,lifetime-1).is_empty() and field.result_pose(damage,lifetime).is_empty(),"expiry")
		if DisplayServer.get_name()!="headless":
			field.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			var feet:=Vector2i((field.global_position+field.origin+s.position(enemy)).floor())
			var source:=Rect2i(55,9,35,14) if damage<0 else Rect2i(17,81 if damage==15 else 33,10,22)
			var start:=feet+(Vector2i(-17,-51) if damage<0 else Vector2i(-20,-58))
			var sheet:Image=field.combat_sheet.get_image()
			var opaque:=0
			var matches:=0
			for y in source.size.y:
				for x in source.size.x:
					var p:=Vector2i(x,y)
					var color:=sheet.get_pixelv(source.position+p)
					if color.a<1:continue
					opaque+=1
					if image.get_pixelv(start+p).to_html(false)==color.to_html(false):matches+=1
			check(opaque>20 and matches==opaque,"atlas pixels %d/%d damage %d"%[matches,opaque,damage])
		ticks(25)
	print("MAP",s.scene_id," hit and MISS ",DisplayServer.get_name())
