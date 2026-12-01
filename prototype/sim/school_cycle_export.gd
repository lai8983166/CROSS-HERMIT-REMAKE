extends RefCounted
## Materialize a completed remake school's persistent fields on its new-game origin.
const Cycle := preload("res://sim/school_cycle_session.gd")
const Inherit := Cycle.Inherit
const BASE := Cycle.BASE
const ORIGIN := "res://data/school_cycle_origin.bin"
const ORIGIN_SHA := "04f0cefdb9733decd5787b13d39524532e430f718d7e80861ef3527940c2d232"

static func _write(raw: PackedByteArray, start: int, values: Array, width: int, stride: int) -> void:
	for i in values.size():
		var offset := start+stride*i
		match width:
			1:raw[offset] = int(values[i]) & 255
			2:raw.encode_s16(offset,values[i])
			4:raw.encode_s32(offset,values[i])


static func from_year(view: Dictionary, grades: Dictionary) -> PackedByteArray:
	if view.get("phase") != "school_year_complete" or FileAccess.get_sha256(ORIGIN) != ORIGIN_SHA:
		return PackedByteArray()
	var b: Dictionary = view.bundle
	var school: Dictionary = b.school
	if [school.month,school.week] != [15,5]:
		return PackedByteArray()
	var raw := FileAccess.get_file_as_bytes(ORIGIN).decompress(Cycle.Save.SAVE_BYTES,FileAccess.COMPRESSION_GZIP)
	if raw.size() != Cycle.Save.SAVE_BYTES:
		return PackedByteArray()
	raw.encode_s16(0,7)
	raw.encode_u32(4,0x10002)
	raw.encode_s32(0x7a511c-BASE,school.global_total_511c)
	_write(raw,0x7a528c-BASE,[school.difficulty,school.month,school.week,b.adv_background],2,2)
	raw.encode_s16(0x7a5260-BASE,school.student_count)
	raw.encode_s16(0x7a528a-BASE,school.teacher_count)
	_write(raw,0x7a5210-BASE,school.raw_student_ids,2,2)
	_write(raw,0x7a5262-BASE,school.raw_teacher_ids,2,2)
	_write(raw,0x7a5120-BASE,school.availability,1,1)
	_write(raw,0x7aaa12-BASE,school.group_raw_bytes,1,1)
	_write(raw,0x7aaaa4-BASE,school.derived_teacher_ids,2,2)
	_write(raw,0x7aaaae-BASE,school.derived_teacher_indices,2,2)
	for i in 5:
		_write(raw,0x7aaab8-BASE+8*i,school.derived_student_ids[i],2,2)
		_write(raw,0x7aaae0-BASE+8*i,school.derived_student_indices[i],2,2)
	raw.encode_s16(0x7a55f6-BASE,b.flags["0x7a55f6"])
	raw.encode_s16(0x7a55f8-BASE,school.reset_groups)
	raw.encode_s16(0x7a55fa-BASE,school.adventure_gate)
	raw.encode_s16(0x7aab0a-BASE,school.lecture_active)
	for i in 4:
		raw.encode_s16(0x7aab10-BASE+[0,2,6,4][i],school.lecture_work_fields[i])
	var ledger: Dictionary = view.get("planning",{}).get("ledger",{})
	if not ledger.is_empty():
		raw.encode_s16(Cycle.LEDGER_COUNT,ledger.entries.size())
		_write(raw,0x7a55fc-BASE+1,ledger.unlock_flags,1,1)
		for i in ledger.entries.size():
			var offer: Dictionary = ledger.entries[i]
			var slot: int = Cycle.LEDGER+16*i
			raw.encode_s16(slot,offer.id)
			raw[slot+2] = 1
			_write(raw,slot+3,offer.metadata,1,1)
			raw[slot+6] = offer.busy
			_write(raw,slot+8,[offer.limit,offer.duration,offer.busy_elapsed,offer.elapsed],2,2)
	_write(raw,0x7a5b64-BASE,school.course_unlocked_flags,1,1)
	_write(raw,0x7aa9ea-BASE,school.course_counts,2,2)
	for t in school.course_buffers.size():
		for row in school.course_buffers[t]:
			var at: int = 0x7a5bca-BASE+t*1000+row[0]*10
			_write(raw,at,row.slice(1,3),1,1)
			_write(raw,at+2,row.slice(3,6),2,2)
			_write(raw,at+8,row.slice(6,8),1,1)
	# Departures park complete records outside the active roster until the source
	# chapter restores them. Serialize either representation without re-enrollment.
	var participants: Array = b.participants.duplicate()
	var growth: Array = b.growth.duplicate()
	var history: Array = b.records.duplicate()
	var counts: Array = b.counts.duplicate()
	var relationships: Array = school.relationships.duplicate()
	for key in ["chapter071_absent","chapter076_absent","chapter082_absent"]:
		if b.has(key):
			var absent: Dictionary = b[key]
			participants.append(absent.participants)
			growth.append(absent.growth)
			history.append(absent.records)
			counts.append(absent.counts)
			relationships.append_array(absent.relationships)
	for rel in relationships:
		raw[0x7d3d71-BASE+68*Cycle._pair_id(rel.from)+Cycle._pair_id(rel.to)] = rel.value
	_write(raw,Inherit.ITEMS,b.item_flags,2,2)
	for record in participants:
		var role: int = Inherit.ROLES+record.character_id*0x4a0
		var pack: int = Inherit.PACKAGES+record.character_id*0x124
		raw.encode_s16(role+6,record.job)
		raw[role+0x50] = record.level_50
		_write(raw,role+12,record.attributes,1,8)
		_write(raw,role+16,record.growth_pools,4,8)
		_write(raw,role+0x52,record.equipped_skills,2,2)
		_write(raw,role+0x62,record.equipped_items,2,2)
		_write(raw,role+0xb8,record.skill_statuses,1,12)
		_write(raw,pack+0xf9,record.unlock_flags,1,1)
	for record in growth:
		var pack: int = Inherit.PACKAGES+record.character_id*0x124
		if record.has("staged_package"):
			_write(raw,pack,record.staged_package,4,4)
		raw.encode_s32(pack+0x20,record.staged_total)
	for record in history:
		var pack: int = Inherit.PACKAGES+record.character_id*0x124
		_write(raw,pack+0x24,record.week_records,1,1)
		_write(raw,pack+0xd7,record.job_progress,1,1)
	for record in counts:
		raw.encode_s16(Inherit.PACKAGES+record.character_id*0x124+0x120,record.count)
	for id in b.get("personal_spending",{}):
		raw.encode_s32(Inherit.PACKAGES+int(id)*0x124+0x11c,b.personal_spending[id])
	for mission in grades:
		raw[0x7a54ca-BASE+int(mission)] = grades[mission]
	Inherit.seal(raw)
	return raw
