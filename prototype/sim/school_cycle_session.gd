extends RefCounted
const Inherit := preload("res://sim/school_year_inheritance.gd")
const Adventures := preload("res://sim/school_return_adventures.gd")
const Player := preload("res://sim/school_ybc_player.gd")
const Save := Inherit.Save
const BASE := Save.BASE
const ORIGIN := "res://data/school_cycle_origin.bin"
const ORIGIN_SHA := "04f0cefdb9733decd5787b13d39524532e430f718d7e80861ef3527940c2d232"
const OPTIONS := "res://data/school_cycle_options.bin"
const OPTIONS_SHA := "37afcfb7c0eb51004162e9a6ca6b12b3f2efe0021061dfcd681ce049ea26950d"

var raw := PackedByteArray()
var native_page_waits := false
var phase := ""
var player := Player.new()
var source_sha := ""

func load_school(bytes: PackedByteArray) -> bool:
	var fields := Save.decode(bytes)
	if fields.is_empty() or fields.date not in [[15,5],[4,1],[4,2]]:
		return false
	raw = bytes.duplicate()
	player = Player.new()
	source_sha = fields.source_sha256
	phase = "final_school" if fields.date == [15,5] else "school"
	return true


static func _pair_id(id: int) -> int:
	return id-55 if id > 100 else id


## Original school arrangement submission (4A6A10). Class output is seven words.
static func submit(raw_school: PackedByteArray) -> bool:
	var participating := []
	var groups := []
	for group in 5:
		var group_at := 0x7aaa12-BASE+28*group
		var teacher := raw_school.decode_s16(group_at)
		var members := []
		for i in 4:
			var student := raw_school.decode_s16(group_at+16+2*i)
			if student >= 0:
				if student not in range(1,46):
					return false
				members.append(student)
		groups.append(members)
		if teacher != -1 and teacher not in range(101,121):
			return false
		var rating := [0,0,0,-13108,-13108,-13108,-13108]
		if teacher >= 0:
			rating[0] = 1
		if teacher >= 0 and not members.is_empty():
			var ids: Array = [teacher]+members
			var total := 0
			for a in ids:
				for b in ids:
					if a != b:
						total += raw_school.decode_s8(0x7d3d71-BASE+_pair_id(a)*68+_pair_id(b))
			var avg := int(total/(ids.size()*(ids.size()-1)))
			rating[1] = avg
			rating[2] = 1
			for threshold in [16,31,46,61,76,91]:
				if avg >= threshold:
					rating[2] += 1
			if raw_school[group_at+3] == 1:
				rating[0] = 5 if raw_school.decode_s16(group_at+8)<0 else 4
				if rating[0] == 4:
					for k in 4:
						rating[3+k] = raw_school.decode_s16(group_at+6+2*k)
			elif raw_school.decode_s16(0x7aab0a-BASE) == 0:
				rating[0] = 3
			else:
				rating[0] = 2
				participating.append(group)
				for k in 4:
					rating[3+k] = raw_school.decode_s16(0x7aab10-BASE+[0,2,6,4][k])
		var result_at := 0x7a529a-BASE+112*group
		for k in 7:
			raw_school.encode_s16(result_at+2*k,rating[k])
		raw_school.encode_s16(0x7a5304-BASE+112*group,0)
	raw_school.encode_s16(0x7a5296-BASE,0)
	raw_school.encode_s16(0x7a5298-BASE,0)
	if participating.is_empty():
		return true
	var mission := raw_school.decode_s16(0x7aab16-BASE)
	var missions: Array = Adventures.rules().get("adventures",[])
	if mission < 1 or mission > missions.size():
		return false
	var rounds: Array = missions[mission-1].rounds
	raw_school.encode_s16(0x7a5294-BASE,mission)
	raw_school.encode_s16(0x7a5298-BASE,rounds.size())
	for r in rounds.size():
		var form: Dictionary = rounds[r]
		var shift := r*112
		raw_school.encode_s16(0x7a5308-BASE+shift,form.scene_id)
		var count := 0
		var teachers := 0
		for g in 5:
			var selector: int = form.selection_word & 2047
			if not ((selector == 1 and g in participating) or (selector == 2 and form.selection_word & (1<<(11+g)))):
				continue
			raw_school.encode_s16(0x7a52fa-BASE+shift+2*teachers,raw_school.decode_s16(0x7aaa12-BASE+28*g))
			teachers += 1
			for student in groups[g]:
				raw_school.encode_s16(0x7a52a8-BASE+shift+2*count,g)
				raw_school.encode_s16(0x7a52d0-BASE+shift+2*count,student)
				count += 1
		raw_school.encode_s16(0x7a5304-BASE+shift,teachers)
		raw_school.encode_s16(0x7a52f8-BASE+shift,count)
	return true


const LEDGER := 0x7a5662 - BASE
const LEDGER_COUNT := 0x7a5b62 - BASE


static func _remove_offer(data: PackedByteArray, index: int, size_before: int) -> void:
	for i in range(index,size_before-1):
		var slot := LEDGER+16*i
		# 4AA0E0 leaves the active byte, padding and final inactive slot in place.
		for offset in [0,1,3,4,5,6,8,9,10,11,12,13,14,15]:
			data[slot+offset] = data[slot+16+offset]
	data.encode_s16(LEDGER_COUNT,size_before-1)


static func _age_offers(data: PackedByteArray) -> bool:
	var size_before := data.decode_s16(LEDGER_COUNT)
	if size_before < 0 or size_before > 80:
		return false
	if data.decode_s16(0x7a5298-BASE) > 0:
		var mission := data.decode_s16(0x7a5294-BASE)
		for index in size_before:
			var pos := LEDGER+16*index
			if data.decode_s16(pos) != mission:
				continue
			if data.decode_s16(pos+10) < 1:
				_remove_offer(data,index,size_before)
			else:
				data[pos+6] = 1
				data.encode_s16(pos+12,0)
			break
	var expired := []
	for index in data.decode_s16(LEDGER_COUNT):
		var pos := LEDGER+16*index
		var age := data.decode_s16(pos+14)+1
		data.encode_s16(pos+14,age)
		if data[pos+6] == 0:
			data.encode_s16(pos+12,0)
		elif data[pos+6] == 1:
			var busy_age := data.decode_s16(pos+12)+1
			data.encode_s16(pos+12,busy_age)
			if busy_age >= data.decode_s16(pos+10):
				data[pos+6] = 0
		var limit := data.decode_s16(pos+8)
		if limit >= 0 and age >= limit:
			expired.append(data.decode_s16(pos))
	for mission in expired:
		var count := data.decode_s16(LEDGER_COUNT)
		for i in count:
			if data.decode_s16(LEDGER+16*i) == mission:
				_remove_offer(data,i,count)
				break
	return true


func confirm_year() -> bool:
	if phase != "final_school" or FileAccess.get_sha256(OPTIONS) != OPTIONS_SHA:
		return false
	var candidate := raw.duplicate()
	if not submit(candidate) or not _age_offers(candidate):
		return false
	candidate = Inherit.transform(candidate)
	if candidate.is_empty():
		return false
	return _begin_first_week(candidate)


func new_game() -> bool:
	if FileAccess.get_sha256(ORIGIN) != ORIGIN_SHA:
		return false
	var candidate := FileAccess.get_file_as_bytes(ORIGIN).decompress(Save.SAVE_BYTES,FileAccess.COMPRESSION_GZIP)
	if candidate.size() != Save.SAVE_BYTES:
		return false
	candidate.encode_s16(0,7)
	candidate.encode_u32(4,0x10002)
	# The v7 writer numbers the remaining inactive role records after new-game setup.
	for id in range(45,65):
		candidate.encode_s16(Inherit.ROLES+id*0x4a0,id)
	source_sha = ORIGIN_SHA
	player = Player.new()
	return _begin_first_week(candidate)


func _begin_first_week(candidate: PackedByteArray) -> bool:
	# 4D3510 advances the reset calendar before dispatching CH001 at 4/1.
	candidate.encode_s16(0x7a5290-BASE,1)
	candidate.encode_s16(0x7a55fa-BASE,0)
	candidate.encode_s16(0x7a55f6-BASE,11)
	var rules := Inherit.Return._rules()
	for id in Inherit.STARTERS:
		var pack: int = Inherit.PACKAGES+id*0x124
		var role: int = Inherit.ROLES+id*0x4a0
		var member := {"attributes":[],"job_progress":[],"unlock_flags":[]}
		for k in 7:
			member.attributes.append(candidate[role+12+8*k])
		for k in 32:
			member.job_progress.append(candidate.decode_s8(pack+0xd7+k))
		for k in 30:
			member.unlock_flags.append(candidate[pack+0xf9+k])
		Inherit.Return.Week.apply_unlocks(member,4,1,rules.week)
		for k in 30:
			candidate[pack+0xf9+k] = member.unlock_flags[k]
	raw = candidate
	_start_story("003","opening")
	return player.status == "page"


func _start_story(id: String, status: String) -> void:
	Inherit.seal(raw)
	player.native_page_waits = native_page_waits
	player.start(id,Save.decode(raw))
	phase = status


func advance(choice := -1) -> void:
	if phase not in ["opening","entry","aftermath","second_week","return_entry"]:
		return
	player.advance(choice)
	if player.status != "end":
		return
	raw.encode_s16(0x7a5292-BASE,player.state.adv_background)
	raw.encode_s16(0x7a55f6-BASE,player.state.flags["0x7a55f6"])
	match phase:
		"opening","second_week": phase = "workroom"
		"aftermath":
			raw.encode_s16(0x7a5290-BASE,2)
			_start_story("008","second_week")
		"entry":
			_school_setup()
			phase = "school"
		"return_entry":
			Inherit.seal(raw)
			phase = "school"


func begin_aftermath(returned: PackedByteArray) -> bool:
	if phase != "school" or raw.decode_s16(0x1a8) != 1 or Save.decode(returned).get("date") != [4,2]:
		return false
	raw = returned.duplicate()
	# CH003 dispatches CHAPTER007 before the calendar advances to the CH001 dispatch.
	raw.encode_s16(0x7a5290-BASE,1)
	_start_story("007","aftermath")
	return player.status == "page"


func enter_school() -> bool:
	if phase != "workroom":
		return false
	if raw.decode_s16(0x1a8) == 2:
		_start_story("009","return_entry")
	else:
		_start_story("006","entry")
	return true


func _school_setup() -> void:
	# First week after the reset contains one mandatory, single-round adventure.
	raw.encode_s16(0x7a55fa-BASE,1)
	raw.encode_s16(0x7a55f8-BASE,0)
	raw[0x7a55fc-BASE+1] = 1
	raw.encode_s16(0x7a5b62-BASE,1)
	var offer := 0x7a5662-BASE
	raw.encode_s16(offer,1)
	for k in 5:
		raw[offer+2+k] = [1,3,0,0,0][k]
	for k in 4:
		raw.encode_s16(offer+8+2*k,[1,0,0,0][k])
	for k in 8:
		raw.encode_s16(0x7aab0a-BASE+2*k,[1,0,0,3,0,0,1,0][k])
	raw[0x7aaa15-BASE] = 0
	raw[0x7aaa20-BASE] = 3
	var templates: Array = Inherit.Return._rules().school.course_rules.templates
	for t in templates:
		if t.month*6+t.week<=25 and t.category != 0 and t.key != 0:
			raw[0x7a5b64-BASE+t.work_id] = 1
	raw.encode_s16(0,7)
	raw.encode_u32(4,0x10002)
	_apply_options(raw)
	Inherit.seal(raw)


static func _apply_options(target: PackedByteArray) -> void:
	# 4D7720 serializes the live options, initialized from the shipped OPTION.BIN.
	var options := FileAccess.get_file_as_bytes(OPTIONS)
	for i in options.size():
		target[Inherit.ROLES-40+i] = options[i]


func save_image() -> PackedByteArray:
	if phase not in ["school","final_school"] or FileAccess.get_sha256(OPTIONS) != OPTIONS_SHA:
		return PackedByteArray()
	var output := raw.duplicate()
	output.encode_s16(0,7)
	output.encode_u32(4,0x10002)
	_apply_options(output)
	Inherit.seal(output)
	return output


func save_school(path: String) -> bool:
	var output := save_image()
	if output.is_empty() or FileAccess.file_exists(path):
		return false
	var temporary := path + ".tmp-%d" % Time.get_ticks_usec()
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if not file:
		return false
	var ok := file.store_buffer(output)
	file.close()
	if ok and not FileAccess.file_exists(path):
		ok = DirAccess.rename_absolute(temporary,path) == OK
	else:
		ok = false
	if not ok:
		DirAccess.remove_absolute(temporary)
	return ok
