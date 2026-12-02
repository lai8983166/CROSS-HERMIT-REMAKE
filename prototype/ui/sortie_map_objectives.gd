extends RefCounted
## The player and school preview use the same scenario object and region identifiers.
const Combat := preload("res://sim/school_combat_session.gd")
const Sortie := preload("res://sim/school_sortie_session.gd")


static func populate(session: Combat, menu, names: Dictionary) -> void:
	for unit in session.units:
		var id: int=session.unit_key(unit)
		if session.scene_id==31 and id in Sortie.ThirtyOne.ESCORTS:
			names[id]="葛斯貝布洛学生 %d" % (1238-id)
			names[unit.character_id]=names[id]
			menu.add_item(names[id],id)
		if unit["controllable"]:continue
		names[id]="%s #%d" % ["塔/泉" if unit["character_id"] in range(387,405) else "宝箱" if unit["character_id"] in [405,406] else "障碍" if unit["character_id"] in range(411,415) else "敌人",1250-id]
		if session.scene_id==5 and id in [1247,1248,1239]:
			names[id] = {1247:"泉",1248:"石碑",1239:"首領"}[id]
			menu.add_item(names[id],id)
			continue
		if session.scene_id==35:names[id]="训练石像 #%d" % [1250-id]
		if session.scene_id==7 and id in [1248,1247]:names[id]="薛莉尔" if id==1248 else "艾尔雪"
		if session.scene_id in [21,22,24] and unit.character_id in [388,394]:
			names[id]=("%s #%d" % ["守護塔" if unit.character_id==388 else "聖者之泉",1250-id])
		if session.scene_id in [44,45] and id==1249:names[id]="黑衣施咒者" if session.scene_id==44 else "毀滅之王"
		if session.scene_id==45 and id==1248:names[id]="毀滅之王（第二形态）"
		if session.scene_id==41 and id in [1249,1248]:names[id]="雪原首领" if id==1249 else "中央守护塔"
		if session.scene_id==24 and id in [1241,1240]:names[id]="避难者 #%d" % (1250-id)
		if session.scene_id==20 and id==1244:names[id]="匍伏蔓延而來之物"
		if session.scene_id==6 and id==1245:names[id]="燈火的盾衛－班奇涅爾"
		if session.scene_id==10 and id==1249:names[id]="法爾德長老"
		if (session.scene_id==24 and id in [1241,1240]) or (session.scene_id==20 and id in range(1244,1250)) or (session.scene_id==10 and id==1249) or (session.scene_id==6 and id==1245) or (session.scene_id in [4,22,24,29,31,32,33,35,41,44,45] and unit["category"]==5) or Sortie._capture_role(unit["character_id"]) or (session.scene_id==7 and id in [1248,1247]):menu.add_item(names[id],id)
	if session.scene_id==31:menu.add_item("西南撤退区",1)
	if session.scene_id==24:menu.add_item("避难区域",1)
	if session.scene_id==13:
		for n in range(1,10):menu.add_item("石碑 %d" % n if n<=3 else "祈祷点 %d" % n,n)
	if session.scene_id==10:
		for n in range(1,7):menu.add_item("护送停靠区 %d" % n,n)
	if session.scene_id==7:
		menu.add_item("会合区域",1)
		menu.add_item("护送终点",2)
	if session.scene_id in [14,15]:menu.add_item("地下城砦出口",1)
	elif session is Sortie and session.january_active and not session.catalog.regions.get("1",[]).is_empty():
		menu.add_item("地下迷宮出口",1)
	if session.scene_id==17:menu.add_item("撤离区域",0)


static func position(session: Combat, id: int) -> Vector2:
	if not session.ready or id < 0: return Vector2.INF
	var cells: Array
	if id == 0:
		cells = session.catalog.get("exit_cells",[])
	elif id < 1000:
		cells = session.catalog.get("regions",{}).get(str(id),[])
	else:
		var unit := session.find_unit(id)
		return Vector2.INF if unit.is_empty() else session.position(unit)
	if cells.is_empty(): return Vector2.INF
	var cell: int = cells[cells.size()/2]
	return Vector2((cell%session.field_width)*32+16,(cell/session.field_width)*16+8)
