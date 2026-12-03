extends "verify_shared_sortie_orders.gd"
## Check common help switching through actual player input on two different school saves.

func title_at(point: Vector2) -> String:
	motion(point)
	var lines := view._help_lines(view._inspected_member())
	return "" if lines.is_empty() else String(lines[0])


func exercise(_handoff: Dictionary) -> void:
	var member: Dictionary = view.session.controlled_units()[0]
	click(view._roster_position(0)+Vector2(24,26))
	check(view.selected_members == [member.instance_id],"portrait selection")
	check(title_at(Vector2(110,655))=="HP（體力值）","HP help")
	check(title_at(Vector2(204,721)).strip_edges()=="射程","attack range help")
	check(title_at(Vector2(270,720)).is_empty(),"unused stat slot")
	var mode_point := Vector2(431,626)
	check(title_at(mode_point).begins_with("普通攻擊"),"ordinary mode help")
	click(mode_point)
	check(title_at(mode_point).begins_with("技能模式"),"switched mode help")
	click(mode_point)
	check(title_at(mode_point).begins_with("普通攻擊"),"mode restored")
	check(title_at(Vector2(720,500)).is_empty(),"left help hitboxes")
	print("MAP",view.session.scene_id," health, range, unused field, two attack modes and exit")
