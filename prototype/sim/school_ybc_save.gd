extends RefCounted
## School fields read by the original ADV dispatcher. The return flag is reset by the load menu.
const BASE := 0x7a50e8
const SAVE_BYTES := 0x306d4


static func valid_header(raw: PackedByteArray) -> bool:
	if raw.size()!=SAVE_BYTES or raw.decode_u16(0)!=7 or raw.decode_u32(4)>0x10002:return false
	var checksum := 0
	for offset in raw.size():
		if offset<44 or offset>=48:
			checksum+=raw[offset] if raw[offset]<128 else raw[offset]-256
	return checksum==raw.decode_s32(44)


static func roster(raw: PackedByteArray, offset: int, count: int, capacity: int, first: int, last: int) -> Array:
	var ids := []
	if count<0 or count>capacity:return []
	for index in count:
		var id := raw.decode_s16(offset+2*index)
		if id<first or id>last or id in ids:return []
		ids.append(id)
	return ids


static func decode(raw: PackedByteArray) -> Dictionary:
	if not valid_header(raw):return {}
	var month := raw.decode_s16(0x1a6)
	var week := raw.decode_s16(0x1a8)
	if month<4 or month>15 or week<1 or week>5:return {}
	var student_count := raw.decode_s16(0x178)
	var teacher_count := raw.decode_s16(0x7a528a-BASE)
	var students := roster(raw,0x128,student_count,40,1,45)
	var teachers := roster(raw,0x7a5262-BASE,teacher_count,20,101,120)
	if students.size()!=student_count or teachers.size()!=teacher_count:return {}
	var grades := {}
	for mission in range(1,101):grades[mission]=int(raw[0x7a54ca-BASE+mission])
	var spending := {}
	for id in range(1,13):spending[id]=raw.decode_s32(0x7cf468-BASE+0x124*id)
	var groups := []
	var group_teachers := []
	for group in 5:
		var members := []
		for slot in 4:
			members.append(raw.decode_s16(0x7aaa22-BASE+28*group+2*slot))
		groups.append(members)
		group_teachers.append(raw.decode_s16(0x7aaa12-BASE+28*group))
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(raw)
	return {"date":[month,week],"source_sha256":hash_context.finish().hex_encode(),
		"students":students,"teachers":teachers,"availability":Array(raw.slice(0x7a5120-BASE,0x7a5120-BASE+121)),
		"adv_background":raw.decode_s16(0x7a5292-BASE),
		"groups":groups,"group_teachers":group_teachers,"grades":grades,"spending":spending,"flags":{"0x7a55f6":raw.decode_s16(0x7a55f6-BASE),"0x7e11a0":0}}
