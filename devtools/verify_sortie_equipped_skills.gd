extends SceneTree
## Compare the original skill rows and casts on five actual native school saves.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Sortie := Campaign.Sortie
var failures:=0

func check(ok:bool,message:String) -> bool:
	if not ok:failures+=1;printerr(message)
	return ok

func start(h:Dictionary) -> Sortie:
	var s:=Sortie.new()
	if check(s.open(h),"Cannot open school sortie"):
		while s._ending_phase=="opening":s.advance_opening(true)
	return s

func advance(s:Sortie,clocks:int) -> void:
	for frame in range(0,clocks,2):
		while s._ending_phase=="event20":s.advance_event()
		s.tick()

func field_cast(s:Sortie,id:int,skill:int) -> void:
	var u:=s.find_unit(id)
	var before:int=u.limits.mp
	var row:=String(s.catalog.spells.rows[str(skill)]).hex_decode()
	if not check(s.cast_field_spell(id,u.cell,skill),"Reject equipped field skill %d"%skill):return
	var cast:Dictionary=s.healing_spell if skill in [29,31] else s.field_spell
	check(u.limits.mp==before and cast.release==s.elapsed+row.decode_u16(10) and cast.finish==cast.release+row.decode_u16(14),"Payment or clock for skill %d"%skill)
	check(not s.can_cast_spell(id,skill),"Already casting %d"%skill)

func field_replay(h:Dictionary) -> void:
	var s:=start(h)
	if not s.ready:return
	var mage:=s.find_unit(3)
	var healer:=s.find_unit(9)
	var releases:Array=[]
	s.personal_skill_released.connect(func(id,skill):releases.append([id,skill]))
	var healer_mp:int=healer.limits.mp
	check(not s.cast_field_spell(3,Vector2i(1,s.field_height-2),57) and not s.cast_aimed_skill(4,9,20),"Rejected targets")
	field_cast(s,3,57)
	field_cast(s,9,31)
	var mp:int=mage.limits.mp
	check(not s.cast_field_spell(3,mage.cell,59) and mage.limits.mp==mp,"Concurrent cast charged mana")
	advance(s,58)
	check(mage.limits.mp==mp and healer.limits.mp==healer_mp and releases.is_empty(),"MP changed during casting")
	advance(s,2)
	check(mage.limits.mp==mp-15 and healer.limits.mp==healer_mp and releases==[[3,57]],"Barrier release payment")
	advance(s,58)
	check(healer.limits.mp==healer_mp,"Heal charged before release")
	advance(s,2)
	check(healer.limits.mp==healer_mp-30 and releases==[[3,57],[9,31]],"Heal release payment")
	advance(s,60)
	check(mage.get("barrier_until",0)>s.elapsed,"Barrier release")
	field_cast(s,3,59)
	field_cast(s,9,29)
	advance(s,360)
	check(releases==[[3,57],[9,31],[3,59],[9,29]],"Release counts")
	var trace:=s.battle_trace()
	var opcodes:Array=trace.commands.filter(func(r):return r[1]!=1 and r[1]!=2).map(func(r):return r[1])
	check(opcodes==[8,9,7,17] and Campaign._valid_departure_trace(trace,h),"Recorded field skills")
	for row in [[0,17,4,1,1],[0,17,101,1,1],[0,17,9,s.field_width,0]]:
		check(not Campaign._valid_departure_trace({"version":1,"ticks":0,"overflow":false,"commands":[row]},h),"Accepted wrong owner/slot/cell")
	var replay:=Sortie.new()
	check(replay.open(h) and Campaign.Record.run_trace(replay,trace).supported and replay.battle_trace()==trace,"Unmodified native departure replay")
	for u in [mage,healer]:
		check(replay.find_unit(u.instance_id).limits==u.limits,"Replayed HP/MP")
	s.close();replay.close()

func aimed_and_healing(h:Dictionary) -> void:
	var s:=start(h)
	var archer:=s.find_unit(4)
	var enemy:=s.find_unit(1233)
	var healer:=s.find_unit(9)
	# Only this effect check positions one original opponent in weapon range.
	enemy.cell=archer.cell+Vector2i.LEFT
	enemy.from_cell=enemy.cell
	var hp:int=enemy.limits.hp
	var mp:int=archer.limits.mp
	check(s.cast_aimed_skill(4,enemy.instance_id,20) and archer.limits.mp==mp,"Poison Arrow owner or cost")
	healer.limits.hp=10
	s.poisoned_statues[9]={"caster":4,"expiry":600,"next":400,"damage":1}
	field_cast(s,9,29)
	advance(s,88)
	check(not s.aimed_skills[4].released and archer.limits.mp==mp,"Early poison arrow release")
	advance(s,2)
	check(s.aimed_skills[4].released and enemy.limits.hp<hp and archer.limits.mp==mp-30,"Poison arrow release/dealt damage")
	advance(s,56)
	check(healer.limits.hp>=15 and not s.poisoned_statues.has(9),"Restore failed to heal/cleanse")
	check(s.battle_trace().commands.any(func(r):return r.slice(1)==[11,4,enemy.instance_id]),"Aimed target ID in trace")
	s.close()

func interrupted_casts(h:Dictionary) -> void:
	var s:=start(h)
	var mage:=s.find_unit(3)
	var archer:=s.find_unit(4)
	var enemy:=s.find_unit(1233)
	var mage_mp:int=mage.limits.mp
	var archer_mp:int=archer.limits.mp
	var released:Array=[]
	s.personal_skill_released.connect(func(id,skill):released.append([id,skill]))
	field_cast(s,3,57)
	enemy.cell=archer.cell+Vector2i.LEFT
	enemy.from_cell=enemy.cell
	check(s.cast_aimed_skill(4,enemy.instance_id,20),"Aimed interruption setup")
	check(not s.stop(3) and not s.command_attack(3,enemy.instance_id),"Busy caster replaced")
	advance(s,20)
	mage.limits.hp=0
	archer.source_state=2
	advance(s,2)
	check(s.field_spell.is_empty() and s.aimed_skills.is_empty() and released.is_empty(),"Interrupted casts released")
	check(mage.limits.mp==mage_mp and archer.limits.mp==archer_mp,"Interrupted casts charged MP")
	s.close()
	s=start(h)
	mage=s.find_unit(3)
	field_cast(s,3,57)
	mage.limits.mp=4
	advance(s,60)
	check(s.field_spell.released and mage.limits.mp==0,"Release did not clamp current MP")
	mage.limits.hp=0
	advance(s,2)
	check(s.field_spell.is_empty() and mage.limits.mp==0,"Released cast refunded")
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=6 or FileAccess.get_sha256(args[0])!="588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005":quit(2);return
	var image:=FileAccess.get_file_as_bytes(args[0])
	check(image.slice(0x211538+16*29,0x211538+16*29+3)==image.slice(0x211538+16*31,0x211538+16*31+3),"Restore/heal original animation selectors")
	for i in 5:
		var mission:int=[1,2,3,31,44][i]
		var campaign:=Campaign.new()
		if not check(campaign.load_origin(args[i+1]),"Missing source save"):continue
		var h:=campaign.departure()
		var s:=start(h)
		if not check(s.ready and s.scene_id==mission,"Unexpected scene"):continue
		var slots:={}
		for p in h.participants:
			var u:=s.find_unit(p.character_id)
			for skill in p.equipped_skills:
				if skill not in Sortie.PERSONAL_SKILLS:continue
				var row:=image.slice(0x2c2dc8+skill*72,0x2c2dc8+(skill+1)*72)
				check(row.hex_encode()==s.catalog.spells.rows[str(skill)],"MAP%d original row %d"%[mission,skill])
				check(s.can_cast_spell(p.character_id,skill)==(u.limits.mp>=row.decode_u16(8)) and s.skill_reach(p.character_id,skill)>=0,"MAP%d actual slot %d/%d"%[mission,p.character_id,skill])
				slots[skill]=p.character_id
		for teacher in h.prepared.rounds[0].teacher_ids:check(not s.can_cast_spell(teacher,29),"Teacher treated as caster")
		for actor in s.catalog.actors:
			check(image.decode_s8(0x2b2d88+64*int(actor.job)+34)==actor.get("poison_modifier",0),"Original job poison modifier")
		if mission==2:
			check(slots=={57:3,59:3,20:4,29:9,31:9},"Second-week actual skills")
			field_replay(h)
			aimed_and_healing(h)
			interrupted_casts(h)
			campaign.save_version=91
			var old:=start(campaign.departure())
			check(not old.can_cast_spell(4,20) and not old.can_cast_spell(9,29) and not old.can_cast_spell(9,31) and old.can_cast_spell(3,57),"MAP02 v91 changed")
			check(not Campaign._valid_departure_trace({"version":1,"ticks":0,"overflow":false,"commands":[[0,17,9,90,16]]},campaign.departure()),"MAP02 v91 accepted Restore")
			var old_mage:=old.find_unit(3)
			var old_mp:int=old_mage.limits.mp
			check(old.cast_field_spell(3,old_mage.cell,57) and old_mage.limits.mp==old_mp-15,"v91 immediate cost")
			advance(old,60)
			check(old.field_spell.released and old_mage.limits.mp==old_mp-15,"v91 charged twice")
			old.close()
		print("MAP",mission," equipped ",slots)
		s.close()
	print("Original equipped skills, costs, range, releases, active targets and trace: ",failures," failures")
	quit(1 if failures else 0)
