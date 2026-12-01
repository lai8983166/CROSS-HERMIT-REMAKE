extends SceneTree

const Save := preload("res://sim/school_ybc_save.gd")
const Week := preload("res://sim/school_sortie_week.gd")
const Flow := preload("res://sim/school_postbattle_flow.gd")
const Skills := preload("res://sim/school_personal_skills.gd")
const Library := preload("res://ui/school_ybc_library.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(2)
		return
	var cases: Array = Week.Roles._integers(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	for entry in cases:
		if not compare(entry):
			printerr("Mismatch in ",entry.name)
			quit(1)
			return
	print("Matched ",cases.size()," ending and purchase cases")
	quit(0)

func compare(entry: Dictionary) -> bool:
	var raw := FileAccess.get_file_as_bytes(entry.path)
	var fields := Save.decode(raw)
	if fields.get("source_sha256") != entry.sha256:return false
	var spending: Dictionary = fields.spending.duplicate()
	if entry.has("purchases"):
		var member: int = entry.member
		var bundle := purchase_input(raw,fields,member)
		var first: Dictionary = entry.purchases[0]
		var underfunded := bundle.duplicate(true)
		underfunded.school.global_total_511c = int(first.price)-1
		if Skills.purchase(underfunded,member,first.skill).supported:return false
		var capped := bundle.duplicate(true)
		capped.growth[0].growth_pools[0] = 8500000
		if Skills.purchase(capped,member,first.skill).supported:return false
		var flow := Flow.new()
		flow.phase = "returned_school"
		flow.bundle = bundle
		if not flow.execute({"op":"return_plan"}).supported:return false
		for expected in entry.purchases:
			var prices := Skills.purchases(bundle,member)
			if prices.get(expected.skill) != expected.price:return false
			var command := {"op":"return_purchase","member_id":member,"skill":expected.skill}
			var result := flow.execute(command)
			if not result.supported:return false
			bundle = flow.bundle
			var student: Dictionary = bundle.participants[0]
			if student.level_50 != expected.level or student.skill_statuses != expected.statuses or bundle.item_flags != expected.items:
				printerr("Skill ",expected.skill,": level ",student.level_50," expected ",expected.level,
					"; statuses match ",student.skill_statuses==expected.statuses,"; inventory matches ",bundle.item_flags==expected.items)
				return false
			if bundle.personal_spending[member] != expected.score or bundle.school.global_total_511c != expected.balance:return false
			if flow.execute(command).supported:return false
		spending = bundle.personal_spending
	if entry.get("selector_probe",false):
		var player := Library.Player.new()
		player.start("097",{"spending":spending})
		for step in 500:
			if player.status != "page":break
			player.advance()
		return player.status == "end" and player.chapter == entry.chain[-1].trim_prefix("CHAPTER")
	var final_week := Week.story(4,15,fields.grades,[],spending)
	if not final_week.supported or not final_week.terminal:return false
	var lines := []
	for page in final_week.pre_week:
		var texts: PackedStringArray = page.text.split("\n")
		if page.text_indices.size() != texts.size():return false
		for i in page.text_indices.size():
			lines.append([page.chapter,page.text_indices[i],texts[i]])
	if lines != entry.lines:return false
	if not entry.has("purchases"):
		var library := Library.new()
		root.add_child(library)
		library.save_picker.file_selected.emit(entry.path)
		if library.ending_button.disabled:return false
		library.ending_button.pressed.emit()
		for step in 500:
			if library.player.status != "page":break
			library.controls.get_child(0).pressed.emit()
		var ok: bool = library.player.status == "end" and library.player.chapter == entry.chain[-1].trim_prefix("CHAPTER")
		library.free()
		return ok
	return true

func purchase_input(raw: PackedByteArray, fields: Dictionary, member: int) -> Dictionary:
	var role := 0x7bc6ac-Save.BASE + member*0x4a0
	var student := {"character_id":member,"job":raw.decode_s16(role+6),"level_50":raw[role+0x50],
		"skill_statuses":[],"growth_pools":[],"equipped_skills":[]}
	for i in 84:student.skill_statuses.append(raw[role+0xb8+12*i])
	for i in 7:student.growth_pools.append(raw.decode_s32(role+16+8*i))
	for i in 8:student.equipped_skills.append(raw.decode_u16(role+0x52+2*i))
	var items := []
	for i in 360:items.append(raw.decode_u16(0x7aacac-Save.BASE+2*i))
	return {"phase":"school_returned","school":{"month":fields.date[0],"week":fields.date[1],"student_ids":fields.students,"student_count":fields.students.size(),
		"global_total_511c":raw.decode_s32(0x34),"member_profiles":[{"member_id":member,"level_50":student.level_50}]},
		"personal_spending":fields.spending,"growth":[student.duplicate(true)],"participants":[student],"item_flags":items}
