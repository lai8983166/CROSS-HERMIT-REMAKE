extends RefCounted
## Apply the live first battle to its originating native school image.
const Export := preload("res://sim/school_cycle_export.gd")
const Cycle := Export.Cycle
const BASE := Cycle.BASE

static func materialize(origin: PackedByteArray, state: Dictionary, score: Dictionary) -> PackedByteArray:
	if Cycle.Save.decode(origin).get("date") != [4,1] or state.is_empty() or state.school.week != 2:
		return PackedByteArray()
	var raw := origin.duplicate()
	if not Cycle.submit(raw): return PackedByteArray()
	raw.encode_s16(0x7a5296-BASE,1) # Completed round of the just-submitted mission.
	raw.encode_s16(0x7a5290-BASE,state.school.week)
	raw.encode_s32(0x7a511c-BASE,state.score)
	Export._write(raw,0x7a54cb-BASE,state.grades,1,1)
	Export._write(raw,0x7a55fd-BASE,state.ledger.unlock_flags,1,1)
	raw.encode_s16(Cycle.LEDGER_COUNT,state.ledger.entries.size())
	for i in state.ledger.entries.size():
		var offer: Dictionary = state.ledger.entries[i]
		var slot: int = Cycle.LEDGER+16*i
		raw.encode_s16(slot,offer.id)
		raw[slot+2] = 1
		Export._write(raw,slot+3,offer.metadata,1,1)
		raw[slot+6] = offer.busy
		Export._write(raw,slot+8,[offer.limit,offer.duration,offer.busy_elapsed,offer.elapsed],2,2)
	var offers := Cycle.Adventures.available(state.ledger)
	if offers.is_empty(): return PackedByteArray()
	var next: Dictionary = state.ledger.entries.filter(func(row): return row.id == offers[0].id).front()
	Export._write(raw,0x7aab10-BASE,[next.metadata[0],next.metadata[1],next.metadata[2],next.id],2,2)
	Export._write(raw,Cycle.Inherit.ITEMS,state.item_flags,2,2)
	for rel in state.school.relationships:
		raw[0x7d3d71-BASE+68*Cycle._pair_id(rel.from)+Cycle._pair_id(rel.to)] = rel.value
	for result in score.characters:
		var id: int = result.character_id
		var member: Dictionary = state.members[id]
		var role := Cycle.Inherit.ROLES+id*0x4a0
		var pack := Cycle.Inherit.PACKAGES+id*0x124
		raw[role+0x50] = member.level_50
		Export._write(raw,role+12,member.attributes,1,8)
		Export._write(raw,role+16,member.growth_pools,4,8)
		Export._write(raw,role+0xb8,member.skill_statuses,1,12)
		Export._write(raw,pack,result.staged_package,4,4)
		raw.encode_s32(pack+0x20,result.staged_total)
		Export._write(raw,pack+0x24,member.week_records,1,1)
		Export._write(raw,pack+0xd7,member.job_progress,1,1)
		Export._write(raw,pack+0xf9,member.unlock_flags,1,1)
		raw.encode_s16(pack+0x120,member.mvp_count)
	Cycle.Inherit.seal(raw)
	return raw
