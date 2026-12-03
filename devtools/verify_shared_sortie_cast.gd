extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var s=view.session
	var member:=view.session.find_unit(3)
	var mp:int=member.limits.mp
	if s.scene_id==1:ticks(60)
	aim(3,57,true)
	click(view.mini_point(member.cell))
	click(view.field_point(member.cell),MOUSE_BUTTON_RIGHT)
	motion(Vector2(710,400))
	var cast:Dictionary=s.field_spell
	if not check(cast.has("recovery"),"missing timed cast"):return
	check([cast.release-cast.start,cast.recovery-cast.start,cast.finish-cast.start]==[60,107,167],"native phase boundaries "+str(cast))
	# Direct cyan pixel counts from barrier3, sampled every five native clocks.
	var widths:=[0,3,6,10,13,16,20,23,26,30,33,36,40,40,40,40,40,40,40,40,40,40,38,35,32,28,25,22,18,15,12,8,5,2]
	var due:={}
	for clock in 169:
		if clock>0 and clock%2==0:ticks(1)
		if clock==58 and s.scene_id==1:
			var rolls=s.one_mission.route_patrol.rolls
			check(rolls.count==797 and rolls.state==4019309022,"native draws before release")
		if clock==60:
			for impact in s.pending_wards:due[impact.id]=impact.start+23
			check(due.size()==3,"all three recipients "+str(due))
			if s.scene_id==1:
				var rolls=s.one_mission.route_patrol.rolls
				check(rolls.count==806 and rolls.state==3516592039,"shared native draws after release")
				var reference:={3:44,4:36,9:48}
				for id in reference:
					check(absi(due[id]-cast.release-reference[id])<=1,"original ward signal within one clock")
			print("ward due ",due," release ",cast.release)
		for id in due:
			var target:Dictionary=s.find_unit(id)
			check((target.get("barrier_until",0)>s.elapsed)==(s.elapsed>=due[id]),"ward signal boundary")
		var expected:int=s.cast_width(3,clock%2)
		if clock%5==0:check(expected==widths[clock/5],"native pixels at %d"%clock)
		if clock>=167:check(expected==0,"clear at completion")
		check(member.limits.mp==mp-(15 if clock>=60 else 0),"MP at %d"%clock)
		if clock in [10,30,80,138,150,168] and DisplayServer.get_name()!="headless":
			view.field.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			var row := image.get_region(Rect2i(0,78,50,9))
			var width := 0
			for x in 50:
				if row.get_pixel(x,7).to_html(false)=="00ffff":width+=1
			check(width==s.cast_width(3,0,48),"portrait gauge at %d"%clock)
			var output := OS.get_environment("VERIFY_ROSTER_BARS")
			if not output.is_empty():
				check(row.save_png(output.path_join("%d-%d.png"%[s.scene_id,clock]))==OK,"save roster bars")
			var light=view.field.light
			if clock in [30,80]:
				check(not light.layers.is_empty(),"missing EFCT layers at %d"%clock)
				light.hide()
				await RenderingServer.frame_post_draw
				var plain:=root.get_texture().get_image()
				light.show()
				var center:=Vector2i(view.field_point(member.cell))
				var changed:=0
				for y in range(-96,16):
					for x in range(-80,80):
						var p:=center+Vector2i(x,y)
						if image.get_pixelv(p)!=plain.get_pixelv(p):changed+=1
				check(changed>30,"visible light at %d"%clock)
				print("EFCT ",clock," changed pixels ",changed)
			elif clock>=138:check(light.loaded.has("3069") and light.loaded.has("1030"),"recipient and status effects")
			var feet:=Vector2i((view.field.global_position+view.field.origin+s.position(member)).floor())
			var count:=0
			for x in range(-20,20):
				if image.get_pixelv(feet+Vector2i(x,7)).to_html(false)=="00ffff":count+=1
			check(count==expected,"rendered cyan pixels %d expected %d at %d"%[count,expected,clock])
	check(s.field_spell.is_empty() and member.summon_phase=="","return control")
	print("MAP",s.scene_id," cast clocks 0..168 ",DisplayServer.get_name())
