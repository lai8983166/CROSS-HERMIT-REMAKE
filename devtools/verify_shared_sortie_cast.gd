extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var s=view.session
	var member:=view.session.find_unit(3)
	var mp:int=member.limits.mp
	aim(3,57,true)
	click(view.mini_point(member.cell))
	click(view.field_point(member.cell+Vector2i(-2,0)),MOUSE_BUTTON_RIGHT)
	var cast:Dictionary=s.field_spell
	if not check(cast.has("recovery"),"missing timed cast"):return
	check([cast.release-cast.start,cast.recovery-cast.start,cast.finish-cast.start]==[60,107,167],"native phase boundaries "+str(cast))
	for clock in 169:
		if clock>0 and clock%2==0:ticks(1)
		var expected:int=(100*clock/60)*40/100 if clock<60 else 40 if clock<107 else maxi(0,40-(100*(clock-107)/60)*40/100)
		check(s.cast_width(3,clock%2)==expected,"width at %d"%clock)
		check(member.limits.mp==mp-(15 if clock>=60 else 0),"MP at %d"%clock)
		if clock in [30,80,138,168] and DisplayServer.get_name()!="headless":
			view.field.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			var feet:=Vector2i(view.field_point(member.cell).floor())
			var count:=0
			for x in range(-20,20):
				if image.get_pixelv(feet+Vector2i(x,7)).to_html(false)=="00ffff":count+=1
			check(count==expected,"rendered cyan pixels %d expected %d"%[count,expected])
	check(s.field_spell.is_empty() and member.summon_phase=="","return control")
	print("MAP",s.scene_id," cast clocks 0..168 ",DisplayServer.get_name())
