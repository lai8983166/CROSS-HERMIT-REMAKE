extends RefCounted
## 49EE30 on the school save image, with live character records in their disk mirror.
const Save := preload("res://sim/school_ybc_save.gd")
const Return := preload("res://sim/school_postbattle_return.gd")
const BASE := Save.BASE
const ROLES := 0x7bc6ac - BASE
const PACKAGES := 0x7cf34c - BASE
const ITEMS := 0x7aacac - BASE
const STARTERS := [3,4,9]

static func _fill(raw: PackedByteArray, address: int, count: int, value := 0) -> void:
	for i in count:
		raw[address-BASE+i] = value


static func _roster(raw: PackedByteArray) -> void:
	_fill(raw,0x7a5120,240)
	_fill(raw,0x7a5210,80)
	_fill(raw,0x7a5262,40)
	_fill(raw,0x7aaaa4,100,255)
	raw.encode_s16(0x7a5260-BASE,3)
	raw.encode_s16(0x7a528a-BASE,1)
	for group in 5:
		var row := 0x7aaa12-BASE+group*28
		raw.encode_s16(row,-1)
		raw[row+3] = 1
		raw[row+4] = 255
		raw[row+14] = 0
		for off in [6,8,10,12,16,18,20,22]:
			raw.encode_s16(row+off,-1)
	raw.encode_s16(0x7a5262-BASE,101)
	raw[0x7a5120-BASE+101] = 1
	raw.encode_s16(0x7aaa12-BASE,101)
	raw.encode_s16(0x7aaaa4-BASE,101)
	raw.encode_s16(0x7aaaae-BASE,0)
	for slot in STARTERS.size():
		var id: int = STARTERS[slot]
		raw[0x7a5120-BASE+id] = 1
		raw.encode_s16(0x7a5210-BASE+2*slot,id)
		raw.encode_s16(0x7aaa22-BASE+2*slot,id)
		raw.encode_s16(0x7aaab8-BASE+2*slot,id)
		raw.encode_s16(0x7aaae0-BASE+2*slot,slot)


static func _join(raw: PackedByteArray, id: int, cycle: int, rules: Dictionary) -> bool:
	var role := ROLES+id*0x4a0
	var pack := PACKAGES+id*0x124
	var job := raw.decode_s16(role+6)
	if job < 1 or job > 32:
		return false
	var member := {"attributes":[],"job_progress":[],"unlock_flags":[]}
	for i in 7:
		member.attributes.append(raw[role+12+8*i])
	for i in 32:
		member.job_progress.append(raw.decode_s8(pack+0xd7+i))
		raw[pack+0xf9+i] = 0
	raw[pack+0xf8+job] = 1
	for i in 30:
		member.unlock_flags.append(raw[pack+0xf9+i])
	Return.Week.apply_unlocks(member,4,0,rules.week)
	for i in 30:
		raw[pack+0xf9+i] = member.unlock_flags[i]
	for slot in 8:
		var item := raw.decode_s16(role+0x62+2*slot)
		if item > 360:
			return false
		if item > 0:
			var at := ITEMS+(item-1)*2
			var flags := raw.decode_u16(at)
			if flags & 1:
				raw.encode_s16(role+0x62+2*slot,0)
			else:
				raw.encode_u16(at,(flags & 0xf000) | 0x301 | (id<<1))
		var skill := raw.decode_s16(role+0x52+2*slot)
		if skill > 84:
			return false
		if skill > 0:
			if cycle <= 1:
				raw[role+0xb8+12*(skill-1)] = 6
			else:
				raw.encode_s16(role+0x52+2*slot,0)
	return true


static func _reset_calendar(raw: PackedByteArray) -> void:
	raw.encode_s16(0x7a528e-BASE,4)
	raw.encode_s16(0x7a5290-BASE,0)
	raw.encode_s16(0x7a5292-BASE,1)
	raw.encode_s16(0x7a55f8-BASE,1)
	_fill(raw,0x7a55fc,101)
	raw.encode_s16(0x7a5b62-BASE,0)
	_fill(raw,0x7a5b64,101)
	for group in 20:
		raw.encode_s16(0x7aa9ea-BASE+2*group,0)
		for i in 100:
			raw[0x7a5bca-BASE+group*1000+i*10] = 0
	raw.encode_s16(0x7aab0a-BASE,0)
	_fill(raw,0x7a5294,6)
	for group in 5:
		raw.encode_s16(0x7a52f8-BASE+group*0x70,0)
		raw.encode_s16(0x7a5304-BASE+group*0x70,0)
	for i in 80:
		raw[0x7a5664-BASE+i*16] = 0
	_fill(raw,0x7a54ca,300,5)
	_fill(raw,0x7d4f3c,128)
	_fill(raw,0x7d4f3c,11,1)


static func _growth(raw: PackedByteArray, rules: Dictionary) -> void:
	var totals := []
	var points := 0
	for increment in rules.role.attribute_increments:
		points += int(increment)
		totals.append(points)
	for id in 45:
		var role := ROLES+id*0x4a0
		for i in 84:
			var at := role+0xb8+12*i
			raw[at] = 4 if raw[at] in range(1,7) else 0
		if id == 0:
			continue
		raw.encode_s32(PACKAGES+id*0x124+0x11c,0)
		points = 0
		for i in 7:
			var at := role+12+8*i
			raw[at] >>= 1
			var pool: int = totals[raw[at]]
			raw.encode_s32(at+4,pool)
			points += pool
		raw[role+0x50] = Return.Growth._level(points,rules.role.level_thresholds)
	for i in 360:
		raw.encode_u16(ITEMS+2*i,(raw.decode_u16(ITEMS+2*i) & 0xf0ff) | 0x100)


## Takes the persisted globals at the original end-of-year confirmation boundary.
static func transform(input: PackedByteArray) -> PackedByteArray:
	if input.size() != Save.SAVE_BYTES or input.decode_s16(0x1a6) != 15 or input.decode_s16(0x1a8) != 5:
		return PackedByteArray()
	var raw := input.duplicate()
	var cycle := clampi(raw.decode_s16(0x7a528c-BASE)+1,1,99)
	raw.encode_s16(0x7a528c-BASE,cycle)
	_reset_calendar(raw)
	_roster(raw)
	var rules := Return._rules()
	if rules.is_empty():
		return PackedByteArray()
	for id in STARTERS:
		if not _join(raw,id,cycle,rules):
			return PackedByteArray()
	_growth(raw,rules)
	return raw


static func seal(raw: PackedByteArray) -> void:
	var sum := 0
	for i in raw.size():
		if i < 44 or i >= 48:
			sum += raw.decode_s8(i)
	raw.encode_s32(44,sum)
