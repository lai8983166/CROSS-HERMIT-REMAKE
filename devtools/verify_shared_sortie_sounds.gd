extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var played: Array = []
	view.effects_audio.sound_started.connect(func(id):played.append(id))
	var enemy := approach_enemy()
	if not check(not enemy.is_empty(), "approach real opponent"):return
	select_role(4)
	var actor:=view.session.find_unit(4)
	var skin:Dictionary=view.session.catalog.skins[actor.skin_key]
	print("bow ",actor.skin_key," ",skin.source.local_file," ",skin.actions.basic_attack.S.block," ",skin.actions.basic_attack.S.animation)
	click(view.mini_point(enemy.cell))
	click(hit_point(enemy), MOUSE_BUTTON_RIGHT)
	var s = view.session
	var markers := {}
	var sounds := {}
	for i in 600:
		var first := played.size()
		ticks(1)
		for hit in s.combat_feedback:
			if hit.attack != 106 or hit.reaction == 0:continue
			var clip: int = view.field.light.hit_program(hit)
			var events: Array = view.effects_audio.catalog.tracks["EFCT.BIN"][str(clip)].events
			for event in events:
				var age: int = 2*(s.frame-hit.frame)
				if int(event[0]) in [age, age+1] and int(event[1]) in played.slice(first):
					markers[clip]=true
					sounds[int(event[1])]=true
		if sounds.size()>=2 and 10 in played:break
	print("MAP",s.scene_id," bow and hit programs ",markers.keys()," hit WAVs ",sounds.keys())
	check(10 in played and sounds.size()>=2, "bow release and distinct original impact WAVs")
	for channel in view.effects_audio.channels:
		check(channel.bus == &"Original Effects", "effect volume routing")
		check(channel.stream != null and channel.stream.get_length() > 0, "decoded original WAV")
