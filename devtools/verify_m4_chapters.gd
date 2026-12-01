extends SceneTree
## Compare complete reader sessions against observations produced independently of Godot.
const Save := preload("res://sim/school_ybc_save.gd")
const Player := preload("res://sim/school_ybc_player.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		quit(2)
		return
	var base := Save.decode(FileAccess.get_file_as_bytes(args[0]))
	var suite = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if base.is_empty() or not suite is Dictionary or suite.get("schema") != 1:
		quit(2)
		return
	var covered := {}
	var total := 0
	for entry in integers(suite.cases):
		if not compare(entry, base):
			printerr("Mismatch in ", entry.chapter, " with ", entry.inputs)
			quit(1)
			return
		covered[entry.chapter] = true
		total += 1
	print(JSON.stringify({"chapters":covered.size(),"cases":total,"source_sha256":base.source_sha256}))
	quit(0 if covered.size() == 153 else 1)

func chapter_id(value: Variant) -> String:
	return str(value).to_upper().trim_prefix("CHAPTER")

func compare(entry: Dictionary, base: Dictionary) -> bool:
	var initial := base.duplicate(true)
	for key in entry.inputs.get("mission_grades", {}):
		initial.grades[int(key)] = int(entry.inputs.mission_grades[key])
	if entry.inputs.get("ending_selector") != null:
		for member in range(1,12):
			initial.spending[member] = int(int(member) == int(entry.inputs.ending_selector))
	if initial.source_sha256 != entry.inputs.save_sha256 or not school_matches(initial,entry.before):
		return false
	var choices: Array = entry.inputs.get("choices", [])
	var index := 0
	var displayed := 0
	var reader := Player.new()
	reader.start(chapter_id(entry.chapter), initial)
	for step in 10000:
		match reader.status:
			"page":
				var page_text := PackedStringArray()
				for pair in reader.lines.slice(displayed):
					page_text.append(reader.catalog.chapters[pair[0]].texts[int(pair[1])])
				if page_text.is_empty() or reader.text != "
".join(page_text):return false
				displayed = reader.lines.size()
				reader.advance()
			"menu":
				if index >= choices.size():return false
				var menu: Array = entry.menus[index]
				var menu_text := []
				for label in menu[2]:
					menu_text.append(reader.catalog.chapters[reader.chapter].texts[int(label)])
				if reader.options != menu_text or reader.chapter != chapter_id(menu[0]):return false
				reader.advance(int(choices[index]))
				index += 1
			"end":
				if displayed != reader.lines.size() or index != choices.size():return false
				var expected_chain := []
				for name in entry.chain:expected_chain.append(chapter_id(name))
				if reader.chain != expected_chain:
					printerr("Chapter chain ",reader.chain," expected ",expected_chain)
					return false
				for field in ["text","effects"]:
					var expected: Array = entry[field].duplicate(true)
					for row in expected:row[0] = chapter_id(row[0])
					var observed: Array = reader.lines if field == "text" else reader.events
					if observed != expected:
						printerr(field," counts ",observed.size()," expected ",expected.size())
						for offset in mini(observed.size(),expected.size()):
							if observed[offset] != expected[offset]:
								printerr("First difference at ",offset,": ",observed[offset]," expected ",expected[offset])
								break
						return false
				return school_matches(reader.state,entry.after)
			_:
				printerr(reader.error)
				return false
	return false

func school_matches(state: Dictionary, expected: Dictionary) -> bool:
	var fields := {"students":state.students,"teachers":state.teachers,"availability":state.availability,
		"event_flag":state.flags["0x7a55f6"],"exit_flag":state.flags["0x7e11a0"],
		"background":state.adv_background,"groups":state.groups,"group_teachers":state.group_teachers}
	for key in fields:
		if fields[key] != expected[key]:
			printerr(key," got ",fields[key]," expected ",expected[key])
			return false
	return true

# JSON represents numbers as floats in Godot. Arrays compare element types strictly.
func integers(value: Variant) -> Variant:
	if value is Array:
		for i in value.size():value[i] = integers(value[i])
	elif value is Dictionary:
		for key in value:value[key] = integers(value[key])
	elif value is float and value == floor(value):
		return int(value)
	return value
