extends SceneTree
const Winter := preload("res://sim/school_winter_story.gd")
const Week := preload("res://sim/school_sortie_week.gd")
const Native := preload("res://sim/school_native_departure.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:quit(2);return
	var raw := FileAccess.get_file_as_bytes(args[0])
	if raw.size()!=0x306d4 or [raw.decode_s16(422),raw.decode_s16(424)]!=[12,3]:quit(2);return
	var expected: Dictionary=Winter.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
	var roster := Native._roster(raw,0x128,raw.decode_s16(0x178),40,1,45)
	var school := {"month":12,"week":3,"student_ids":roster,"availability":Array(raw.slice(56,177))}
	var before := {"phase":"sortie_settled","school":school,"flags":{"0x7a55f6":raw.decode_s16(0x7a55f6-Native.BASE)}}
	for route in expected.routes:
		if not _check(before,route,expected.arrival):
			printerr("Chapter310 mismatch ",route.choices)
			quit(1)
			return
	quit(0)


func _lines(pages: Array) -> Array:
	var result := []
	for page in pages:
		var texts: PackedStringArray=page.text.split(String.chr(10))
		if texts.size()!=page.text_indices.size():return []
		for i in texts.size():result.append([page.text_indices[i],texts[i]])
	return result


func _check(before: Dictionary, route: Dictionary, arrival: Dictionary) -> bool:
	var choices := []
	var lines := []
	for menu in route.menus:
		var partial := Winter.story(12,3,{},choices)
		if not partial.supported or partial.choice_labels!=menu:return false
		lines.append_array(_lines(partial.pre_week))
		choices.append(route.choices[choices.size()])
	var result := Winter.story(12,3,{},choices)
	if not result.supported or not result.choice_labels.is_empty():return false
	lines.append_array(_lines(result.pre_week))
	if lines!=route.lines or _lines(result.week_start)!=arrival.lines:return false
	for section in range(2):
		var observed := []
		for effect in result.effects[section]:observed.append([effect.opcode]+effect.operands)
		if observed!=(route.effects if section==0 else arrival.effects):return false
	var branch := Week.winter_effects(before,result.effects[0])
	if not branch.supported or branch.after!=before:return false
	var next := Week.winter_effects(branch.after,result.effects[1])
	if not next.supported or next.after.flags!={"0x7a55f6":16,"0x7e11a0":1} or next.after.adv_background!=14:return false
	print("CHAPTER310 ",choices," text rows ",lines.size()," joins ",route.effects," roster ",before.school.student_ids.size()," CHAPTER079 flags 16/1")
	return true
