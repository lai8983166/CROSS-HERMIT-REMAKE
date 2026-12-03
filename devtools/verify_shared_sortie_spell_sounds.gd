extends "verify_shared_sortie_skills.gd"

func exercise(_handoff: Dictionary) -> void:
	var cues: Array = []
	view.effects_audio.sound_started.connect(func(id):cues.append([view.session.elapsed,id]))
	for skill in [57,29,31]:
		var role := 3 if skill==57 else 9
		var unit := view.session.find_unit(role)
		aim(role,skill)
		click(view.mini_point(unit.cell))
		click(view.field_point(unit.cell), MOUSE_BUTTON_RIGHT)
		var cast: Dictionary = view.session.field_spell if skill==57 else view.session.healing_spell
		if not check(cast.get("skill")==skill, "issued spell"):return
		var finish := int(cast.finish)
		cues.clear()
		ticks(ceili((finish-view.session.elapsed)/2.0))
		var slots := cues.map(func(row):return row[1])
		print("MAP",view.session.scene_id," skill ",skill," WAV clocks ",cues)
		check(slots.count(33 if skill==57 else 47)==1, "one cast cue over looping effects")
		check({57:49,29:51,31:48}[skill] in slots, "target cue")
