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
	for i in 400:
		ticks(1)
		if 10 in played and 11 in played:break
	print("MAP",view.session.scene_id," attack and impact cues ",played)
	check(10 in played and 11 in played, "bow release and hit WAVs")
	for channel in view.effects_audio.channels:
		check(channel.bus == &"Original Effects", "effect volume routing")
		check(channel.stream != null and channel.stream.get_length() > 0, "decoded original WAV")
