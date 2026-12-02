extends RefCounted
## Read the original chapter stream until a player-visible page, menu or END.
const PATH := "res://data/school_ybc_chapters.json"
const SHA := "990e182a64507edc19a198e1bdc5cb20189ccc7300d73722b2484a6464463eae"
static var catalog: Dictionary = {}
static var jumps := {}

var chapter := ""
var status := ""
var error := ""
var text := ""
var speaker := ""
var speaker_id := -1
var page_indices := []
var offset := 0
var options := []
var lines := []
var chain := []
var events := []
var media_cues := []
var state := {}
var cursor := 0
var register := 0
var boards := {}
var active := -1
var background := -1
# Visible panels have independent text buffers. TEXTACTIVE changes the write
# destination, TEXTCLEAR clears only that panel, and KEYWAIT advances them together.
var native_page_waits := false
var panels := {}
var panel_text := {}
var expressions := {}
var new_text := {}
var background_changed := false
var entering_panels := []

static func source() -> Dictionary:
	if catalog.is_empty():
		var raw := FileAccess.get_file_as_string(PATH).replace(String.chr(13) + String.chr(10),String.chr(10))
		if raw.sha256_text() != SHA:
			return {}
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			catalog = parsed
	return catalog


func start(id: Variant, initial: Dictionary = {}) -> void:
	media_cues.clear()
	status = ""
	error = ""
	text = ""
	speaker = ""
	options.clear()
	lines.clear()
	chain.clear()
	events.clear()
	boards.clear()
	panels.clear()
	panel_text.clear()
	expressions.clear()
	active = -1
	background = -1
	register = 0
	state = initial.duplicate(true)
	for key in ["grades","spending","flags"]:
		if not state.has(key):
			state[key] = {}
	for key in ["students","teachers","availability"]:
		if not state.has(key):
			state[key] = []
	if state.availability.is_empty():
		state.availability.resize(121)
		state.availability.fill(0)
		for role in state.students + state.teachers:
			if role > 0 and role < 121:
				state.availability[role] = 1
	if state.availability.size() != 121:
		_fail("角色可用表长度无效")
		return
	if not state.has("adv_background"):
		state.adv_background = 0
	_enter("%03d" % id if id is int else str(id).to_upper())
	if status != "error":
		advance()


func _fail(reason: String) -> void:
	error = reason
	status = "error"


func _enter(id: String) -> void:
	chapter = id
	cursor = 0
	if not source().get("chapters",{}).has(id) or chain.size() >= 153:
		_fail("无效的章节跳转 " + id)
		return
	chain.append(chapter)
	if not jumps.has(id):
		var lookup := {}
		var rows: Array = catalog.chapters[id].rows
		for i in rows.size():
			lookup[int(rows[i][0])] = i
		jumps[id] = lookup


func _effect(row: Array, op: int) -> void:
	var args := []
	for value in row.slice(2):
		args.append(int(value))
	events.append([chapter,int(row[0]),op,args])
	var id: int = args[0]
	match op:
		91:
			if args[1] != 2:
				_fail("未知的系统寄存器")
			else:
				state.adv_background = id
		144,145:
			var roster: Array = state.teachers if id >= 101 else state.students
			if op == 144 and state.availability[id] == 0:
				if roster.size() >= (20 if id >= 101 else 40):
					_fail("名单超出学校存档容量")
					return
				roster.append(id)
				state.availability[id] = 1
			elif op == 145 and state.availability[id] != 0:
				roster.erase(id)
				for group in state.get("groups",[]):
					for i in group.size():
						if group[i] == id:
							group[i] = -1
				state.availability[id] = 0
		151:
			state.flags["0x7a55f6"] = id
			state.flags["0x7e11a0"] = args[1]
		153:
			# All four original reads target an immediate cell. The VM discards the write.
			if args != [1,6,0]:
				_fail("未知的通用槽读取")


func advance(choice: int = -1) -> void:
	new_text.clear()
	entering_panels.clear()
	background_changed = false
	media_cues.clear()
	if status in ["end","error"]:
		return
	if status == "menu":
		if choice < 0 or choice >= options.size():
			_fail("菜单选择无效")
			return
		register = choice
	elif choice != -1:
		_fail("当前没有选项")
		return
	text = ""
	page_indices.clear()
	options.clear()
	status = ""
	var pending := PackedStringArray()
	while status.is_empty():
		var scene: Dictionary = catalog.chapters[chapter]
		if cursor >= scene.rows.size():
			_fail("章节缺少结束符")
			return
		var row: Array = scene.rows[cursor]
		var op := int(row[1])
		offset = int(row[0])
		# The chapter library can expose each speaker as a reading step. In
		# the opening route the original player sees all changes up to KEYWAIT.
		var native_wait := native_page_waits and chapter in ["003","004","005","006","007","008","009"]
		if not pending.is_empty() and (op in [15,19,61,172] or (
				not native_wait and op in [22,26,27,29,30,33,43])):
			break
		cursor += 1
		match op:
			17:
				var index := int(row[2])
				lines.append([chapter,index])
				page_indices.append(index)
				pending.append(scene.texts[index])
				if not panel_text.has(active):
					panel_text[active] = []
				if not new_text.has(active):
					new_text[active] = panel_text[active].size()
				panel_text[active].append(scene.texts[index])
				var id: int = boards.get(active,0xfffffff)
				speaker_id = id
				speaker = catalog.speakers.get(str(id),"老师" if active in [3,4] else "旁白")
			51:
				if not pending.is_empty():
					break
			22,27,29,30,33:
				var slot := int(row[2])
				boards[slot] = int(row[3])
				expressions[slot] = int(row[4])
				if op in [27,29,30]:
					_open_panel(slot)
				elif op == 22:
					panels.erase(slot)
					panel_text.erase(slot)
			26:
				var previous := int(row[2])
				var slot := int(row[3])
				boards[slot] = int(row[4])
				expressions[slot] = int(row[5])
				var previous_lines: Array = panel_text.get(previous,[])
				panels.erase(previous)
				panel_text.erase(previous)
				_open_panel(slot)
				panel_text[slot] = previous_lines
				if int(row[2]) == 3 and int(row[3]) == 6:
					boards[3] = int(row[4])
			43:
				active = int(row[2])
			59:
				background = int(row[3])
				background_changed = true
			21:
				panels.clear()
				panel_text.clear()
				new_text.clear()
			24:
				var slot := int(row[2])
				if int(row[3]) == 1:
					_open_panel(slot)
				elif int(row[3]) == 2:
					panels.erase(slot)
			28,31,32:
				var slot := int(row[2])
				panels.erase(slot)
				panel_text.erase(slot)
			35:
				var slot := int(row[2])
				if panels.has(slot):
					panels[slot] = int(row[3]) != 2
			40:
				expressions[int(row[2])] = int(row[3])
			44:
				panel_text[active] = []
				new_text.erase(active)
			61:
				for index in row.slice(2):
					options.append(scene.texts[int(index)])
				status = "menu"
			8:
				if register == int(row[2]):
					cursor = jumps[chapter][int(row[3])]
			11:
				cursor = jumps[chapter][int(row[2])]
			15,172:
				_enter(row[2])
			169:
				var mission := int(row[2])
				register = state.grades.get(mission,state.grades.get(str(mission),0))
			171:
				register = ending_member(state.spending)
				if register < 0:
					_fail("个人消费记录无效")
			91,144,145,151,153:
				_effect(row,op)
			19:
				status = "end"
			63,65:
				media_cues.append([op,int(row[2])])
			64:
				media_cues.append([op])
			12,13,20,36,45,46,48,50,56,67,69,74:
				# Visual timing, audio, and sprite commands do not change the dialogue path.
				pass
			_:
				_fail("未知指令 %d，章节 %s 文件偏移 %d" % [op,chapter,int(row[0])])
	if not pending.is_empty():
		text = "\n".join(pending)
		status = "page"


func _open_panel(slot: int) -> void:
	if not panels.has(slot):
		entering_panels.append(slot)
		panel_text[slot] = []
	panels[slot] = true


static func ending_member(spending: Dictionary) -> int:
	# 4D1560 reads signed personal spending totals. A strict comparison keeps
	# the first tied member. The native loop stops before member twelve.
	var winner := 1
	var maximum := 0
	for id in range(1,12):
		var total: Variant=spending.get(id,0)
		if typeof(total)!=TYPE_INT or total < -2147483648 or total > 2147483647:return -1
		if total>maximum:
			winner=id
			maximum=total
	return winner
