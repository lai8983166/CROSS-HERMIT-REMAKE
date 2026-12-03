extends RefCounted
## UnitCtrlWindow (49D160). Common image 3 contains the labels and
## slots; image 20 provides the numbers, with a seven-pixel advance (472BF0).
const Words := preload("res://sim/school_ybc_player.gd")
const Limits := preload("res://sim/school_combat_limits.gd")
const RECOVERY_THRESHOLDS := [30,60,120,180,240,300,600,999]
static var names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/school_battle_display_names.json"))

static var cached_help_font: Font


static func help_typeface(fallback: Font) -> Font:
	if cached_help_font: return cached_help_font
	cached_help_font = fallback
	var path := OS.get_system_font_path("PMingLiU")
	if path.is_empty(): return fallback
	var data := FileAccess.get_file_as_bytes(path)
	if data.is_empty(): return fallback
	var index := 0
	var faces := 1
	while index < faces:
		var candidate := FontFile.new()
		# Choose the collection face before loading data. The first face in
		# mingliu.ttc is fixed-width MingLiU; native GDI selects PMingLiU.
		candidate.set_face_index(0,index)
		candidate.data = data
		faces = candidate.get_face_count()
		if candidate.get_font_name() in ["PMingLiU","新細明體"]:
			candidate.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			candidate.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			candidate.disable_embedded_bitmaps = false
			cached_help_font = candidate
			break
		index += 1
	return cached_help_font


static func draw_help_line(view, at: Vector2, line: String) -> void:
	var typeface := help_typeface(view.font)
	# GDI advances each glyph by its integer width without modern string shaping.
	for character in line:
		view.draw_char(typeface,at,character,12)
		at.x += typeface.get_char_size(character.unicode_at(0),12).x


static func _digits(view, at: Vector2, value: int, width: int, padded := false, tint := Color.WHITE) -> void:
	var digits := str(clampi(value,0,int(pow(10,width))-1))
	var pos := at
	if padded: digits = digits.pad_zeros(width)
	else: pos.x += 7*(width-digits.length())
	for character in digits:
		var n := character.unicode_at(0)-48
		view.draw_piece(view.common[20],pos,Rect2(8*(n%5),12*(n/5),8,12),tint)
		pos.x += 7


static func battle_clock(view, x: int, ticks: int) -> void:
	# 467C20 divides each clock separately, then 472F40 uses COMMON image 20.
	var seconds := maxi(0,ticks) / 60
	var digits := "--:--:--" if ticks < 0 else "%02d:%02d:%02d" % [mini(99,seconds/3600),seconds/60%60,seconds%60]
	for ch in digits:
		var tile := 10 if ch == ":" else 11 if ch == "-" else ch.unicode_at(0)-48
		var source := Vector2(40,24+16*(tile-10)) if tile >= 10 else Vector2(8*(tile%5),24+16*(tile/5))
		view.draw_piece(view.common[20],Vector2(x,6),Rect2(source,Vector2(8,14)))
		x += 7


static func clock(view, at: Vector2, member: Dictionary) -> void:
	var level := clampi(member.input.level,0,50)
	var seconds := maxi(0,(Limits.MINUTES[level]*60-view.session.elapsed)/60)
	_digits(view,at,mini(99,seconds/60),2,true)
	view.draw_piece(view.common[20],at+Vector2(14,0),Rect2(40,0,8,12))
	_digits(view,at+Vector2(21,0),seconds%60,2,true)


static func _condition(view, y: int, title: String, remaining: int, tint: Color) -> void:
	view.write_text(Vector2(84,y+10),title,12)
	_digits(view,Vector2(135,y),remaining/3600%60,2,true,tint)
	_digits(view,Vector2(154,y),remaining/60%60,2,true,tint)


static func details(session, member: Dictionary) -> Dictionary:
	var actor: Dictionary = session.source_actors.get(member.instance_id,session.reserves.get(member.instance_id,{}))
	var source: PackedByteArray = String(actor.get("record_hex","")).hex_decode()
	var input: Dictionary = member.get("input",{})
	var level: int = input.get("level",-1)
	var area := -1
	var condition := -1
	if source.size() == 176:
		level = source[14]
		area = source[0x44]
		condition = source[0x45]
	else:
		var job: Dictionary = session.combat_rules.jobs.get(str(member.job),{})
		var weapon := String(job.get("attack_hex","")).hex_decode()
		if weapon.size() == 72:
			area = mini(32,weapon[0x16])
			condition = weapon[0x1a]
	return {"name":names.characters[member.character_id],"job":names.jobs[member.job],"level":level,
			"area":area,"condition":names.conditions[condition] if condition >= 0 else "",
			"attack":session._packet(member)}


static func draw(view, member: Dictionary) -> void:
	var status := details(view.session,member)
	var combat: Dictionary = status.attack
	var limits: Dictionary = member.limits
	if member.character_id in range(1,46) and view.common.has(30+member.character_id):
		view.draw_texture(view.common[30+member.character_id],Vector2(13,626))
	view.field.draw_unit_pose(view,member,Vector2(36,736),"idle","S",view.field.animation_clock())
	view.field.draw_vitals(view,Vector2(36,736),limits)
	for n in 2:
		var key: String = ["hp","mp"][n]
		_digits(view,Vector2(99,651+n*19),limits[key],3)
		_digits(view,Vector2(130,651+n*19),limits[key+"_max"],3)
		if member.has("recovery"):
			var tier := RECOVERY_THRESHOLDS.find_custom(func(limit):return member.recovery[n] <= limit)
			view.draw_texture(view.common[11+clampi(tier,0,7)],Vector2(154,648+n*19))
	view.write_text(Vector2(79,634),status.name,13,HORIZONTAL_ALIGNMENT_CENTER,91)
	view.write_text(Vector2(196,634),status.job,13)
	if status.level >= 0: _digits(view,Vector2(282,625),status.level,2)
	if member.has("input"): clock(view,Vector2(343,625),member)
	if combat.attack_class == 2:
		view.write_text(Vector2(209,662),"必中",12)
	else: _digits(view,Vector2(211,651),combat.accuracy,3)
	view.write_text(Vector2(270,662),"魔法" if combat.attack_class==2 else "物理",12)
	_digits(view,Vector2(211,670),combat.power,3)
	_digits(view,Vector2(262,670),combat.power+combat.power_range,3)
	view.write_text(Vector2(207,699),status.condition,12)
	var now: int = view.session.elapsed
	var poison_end := 0
	if "poisoned_statues" in view.session:
		poison_end = int(view.session.poisoned_statues.get(member.instance_id,{}).get("expiry",0))
	var ward_end := int(member.get("barrier_until",0))
	_condition(view,716,"毒" if poison_end>now else "無",maxi(0,poison_end-now),Color8(246,111,111))
	_condition(view,735,"物防強化" if ward_end>now else "無",maxi(0,ward_end-now),Color8(24,255,0))
	_digits(view,Vector2(211,716),combat.attack_range,3)
	# Record +44 and +34 are area radius and attack wind-up for the basic action.
	if status.area >= 0: _digits(view,Vector2(211,735),status.area,3)
	_digits(view,Vector2(268,735),combat.cast_ticks,4)
	_digits(view,Vector2(341,651),combat.evasion,3)
	_digits(view,Vector2(341,669),combat.armor,3)
	_digits(view,Vector2(336,689),combat.body,3)
	_digits(view,Vector2(341,716),combat.magic_body,3)
	_digits(view,Vector2(336,735),combat.magic_resist,3)
