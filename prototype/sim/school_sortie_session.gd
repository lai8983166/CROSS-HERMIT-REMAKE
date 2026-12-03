extends "res://sim/school_combat_session.gd"
## Source scenes and predicates on the existing explicit remake combat scheduler.
signal battle_step_finished
signal personal_skill_released(id:int, skill:int)

const Native := preload("res://sim/school_native_departure.gd")
const OneBattle := preload("res://sim/school_one_battle.gd")
const EARLY_CATALOGS := {1:"res://assets/school_one/catalog.json",2:"res://assets/school_two/catalog.json",3:"res://assets/school_three/catalog.json"}
const EARLY_SHAS := {1:"46d97c0732606e0fe0a22212412078829e75fbc9dcffe7d4ab28ab7b02f9ca1d",2:"f27eeeb6b635c1323d215ab879d88c6235f9459825030481b88a20262eab6146",3:"5ef92fee83d56f07b94c1d448d1c9c39870821df3bfc3ed9308b000aa87787e8"}
const TwoBattle := preload("res://sim/school_two_battle.gd")
const ThirtyThree := preload("res://sim/school_thirty_three_battle.gd")
const ElevenBattle := preload("res://sim/school_eleven_battle.gd")
const AttackPaths := preload("res://sim/school_sortie_paths.gd")
const PlayerUnits := preload("res://sim/school_sortie_units.gd")
const PERSONAL_SKIN_SHA := "0e3af871a2a1a9f50c2de2265b3492c89750abff7f654bcb2dbd2868106464bc"
static var _personal_skin_catalog: Dictionary={}
const WINTER_JOBS_SHA := "2234dbdc575df0c83dc3750590f3807f873e3bbbabfeb43e277dd852ffcc4bad"
const JULY_FIVE_PATH := "res://assets/school_july_five/catalog.json"
const JULY_FIVE_SHA := "baaa436fa0a6892cdedb5d50237e0d17f83b86cad582776726622090233bc132"
const SOURCE_PATH := "res://assets/school_sorties/catalog.json"
const SOURCE_SHA := "d272b6ad0da5a0da30676b8ae6ca4273dc045794b6470af419c7f44a14c4d376"
const SCENES_PATH := "res://data/school_adventure_scene_rules.json"
const SCENES_SHA := "c87a1ddcda957cc5b235dd35ef95bcd5385bf91c59aecea0fcb26cfb0d90266c"
const SEVEN_PATH := "res://assets/school_seven/catalog.json"
const SEVEN_SHA := "1e7d03f2b4fdb7517f8e43cc8931121b02fc747e3b881f6f3fbf8b207f24873c"
const January := preload("res://sim/school_january_dungeon.gd")
var january_active:=false
var january_native_path:=true
const Map44Move := preload("res://sim/school_map44_move.gd")
const Map44Attack := preload("res://sim/school_map44_attack.gd")
var map44_attack:Map44Attack
var map44_movement:Map44Move
var player_ground_orders:Map44Move
const Map44Patrol:=preload("res://sim/school_map44_patrol.gd")
var opening_patrol:Map44Patrol
var planning_move:=-1
var planned_move:Dictionary={}
var january_deep
const Dungeon := preload("res://sim/school_fourteen_dungeon.gd")
const TwentyOne := preload("res://sim/school_twenty_one_battle.gd")
const Winter := preload("res://sim/school_winter_battle.gd")
const WINTER_SHA := {32:"ac0f9aa08acbab9b9229cc6798989c6e56f0f91397beae5f643e4a3da572d56a", 44:"61128ee22a0d7353e38410bbdbf7706571736752a149150a0a50334cd3ee8cd0", 29:"ddef1b60756ebd63f1bf414f6e893e5b562d671e1f972a009d8862334312736b", 45:"e04c40f96d7283b216a3a8c659c6820cdc55219cf0b02ea0511e829ca9127fd1"}
const ThirtyOne := preload("res://sim/school_thirty_one_battle.gd")
const THIRTY_ONE_PATH := "res://assets/school_thirty_one/catalog.json"
const THIRTY_ONE_SHA := "42ffb1e8f8dee950d07f0045f5c43b08ca5643d4a5c552a63551dbd5ea82f077"
const FortyOne := preload("res://sim/school_forty_one_battle.gd")
const FORTY_ONE_PATH := "res://assets/school_forty_one/catalog.json"
const FORTY_ONE_SHA := "bb21789ba43bff052a5b40db274b409758203fd11ad7ce44265a15615ae736f4"
const TwentyFour := preload("res://sim/school_twenty_four_battle.gd")
const TWENTY_FOUR_PATH := "res://assets/school_twenty_four/catalog.json"
const TWENTY_FOUR_SHA := "ac47d5327334e3293b74853cead565d1a0c79f8854fc0d34d34c48487a295cec"
const TWENTY_TWO_PATH := "res://assets/school_twenty_two/catalog.json"
const TWENTY_TWO_SHA := "bde3a0f7dfa532ff832a7df22f6eb24a3d20801c0877cf4e6e6eb88eada36b42"
const THIRTY_FIVE_PATH := "res://assets/school_thirty_five/catalog.json"
const THIRTY_FIVE_SHA := "d6e3199f17f70445988bfa4b0f63f3d3405ce41172cacebf7e1d7ab58bd631a7"
const TWENTY_ONE_PATH := "res://assets/school_twenty_one/catalog.json"
const TWENTY_ONE_SHA := "929718b54932a1a71f9bc986022e191218a7be4bc4312051e3752ad18f8136c5"
var siege: TwentyOne
const TWENTY_PATH := "res://assets/school_twenty/catalog.json"
const TWENTY_SHA := "72ca556e391eb80595f21a4b58cb4b33abdd9f097df5b3635d0fe78ef6db76ba"
const FOURTEEN_PATH := "res://assets/school_fourteen/catalog.json"
const FOURTEEN_SHA := "bcb8592021a4bd031b7ada6b19e5f5ddff2fe1f4d8c8834f419498d85b75e932"
const NINE_PATH := "res://assets/school_nine/catalog.json"
const NINE_SHA := "554f8368f8fc2cbad2f806d9e6a3fac116f7835334822f53e84ece1691a3f49d"
# 4DA7F0 scene 9 -> 6A9B60, route 2 -> 6A9A68: (23,67), no wait, end.
const NINE_PATROL_GOAL := Vector2i(23,67)
const Castle := preload("res://sim/school_eighteen_castle.gd")
const EIGHTEEN_PATH := "res://assets/school_eighteen/catalog.json"
const EIGHTEEN_SHA := "f0786cc9fb448261a9b363914675bf2bbcf1c4485cf7e467729cfd970f131004"
const Prayer := preload("res://sim/school_thirteen_prayer.gd")
const THIRTEEN_PATH := "res://assets/school_thirteen/catalog.json"
const THIRTEEN_SHA := "285c29f1c9f9272a4b9ff1cde3c3b2e65442d20e1a1f1c7c13f735b763f65b11"
const TenEscort := preload("res://sim/school_ten_escort.gd")
const TEN_PATH := "res://assets/school_ten/catalog.json"
const TEN_SHA := "c8e490dd15f511aae8ff4c46550d28da47034b8caba99594e12036df60d5aebf"
const SIX_PATH := "res://assets/school_six/catalog.json"
const SIX_SHA := "6950db913e532eed94b4e2f8522cdde8f928c84eb32d9785268ae4952d6fc5fd"
const FOUR_PATH := "res://assets/school_four/catalog.json"
const FOUR_SHA := "c22c94c6e20614b96da655537beba004d66c8704f553ec52bbcf4da5d32567d5"
const MAY_FIVE_JOB_SHA := "bb97f131787378887731413a15b45dbbff92bc78198c918413c651f54d97c0b7"
const Adventures := preload("res://sim/school_return_adventures.gd")
var event_rng := RandomNumberGenerator.new()
var recurring_events: Array = []
var aimed_skills: Dictionary = {}
var poisoned_statues: Dictionary = {}
var field_spell: Dictionary = {}
var healing_spell: Dictionary = {}
var other_field_casts: Dictionary = {}
var healing_impacts: Array = []
var sync_effects := preload("res://sim/sortie_sync_effects.gd").new()
var healing_visuals:Array[Dictionary]=[]
var castle: Castle
var prayer: Prayer
var escort_route: TenEscort
var completed_floor_traces: Array = []
var completed_floor_facts: Array = []
const FLOOR_SCRIPT_SHA := {15:"e131c5e14c983f37660f8ec6850771a1680bddd28e398b7e3b664e5a2533771d",16:"d64a98b2fbbe372cedda9aacca5acf958e5a9c5e0df39753e94137b40098fb06"}
const FLOOR_HASH := {15:"4159b3e78657db9d03fd0a9f24b5d17c25915937904aa649ac8467167c8bec38",16:"31fb311b93f275f02dd3c3c93f22e9ff4e900b252fdccd6f2f530c4c1e7136c7"}
var dungeon: Dungeon
var knight_released := false
var rendezvous := false
var scene_id := 0
var elapsed := 0
var departure: Dictionary = {}
var scene_scripts: Array = []
var timers: Array = []
var ambushed: Array = []
var spawn_points: Array = []
var native_score := {}
var student_death_ticks := {}
var result_loot_time := -1
var result_growth_time := -1
const StudentStrategy := preload("res://sim/school_student_strategy.gd")
var student_orders: StudentStrategy
# Native equipment records and MAPCOM ranges authenticated for these handlers.
const PERSONAL_SKILLS := [11,20,29,31,57,59]
# Global skill row 29 at 6C35F0. Its 611538 animation selects the same poses as 31.
const RESTORE_ROW := "1d000600050201011900780000005a000000050c0000010504030000000000000500050005000500000000000000000000000000000000000721000001000000803e000088130000"
const AIMED_SKILLS := [2,11,20,75]
const TRACE_SKILLS := {7:59,8:57,9:31,10:11,11:20,12:75,13:55,14:48,15:2,17:29}
var ward_impacts := false
var pending_wards: Array[Dictionary]=[]
var student_attack_timeline := false
var cast_timeline := false
var shared_skills := false
var one_mission: OneBattle
var eleven_mission: ElevenBattle
var two_mission: TwoBattle
var three_held: Array[int] = []
var ending_sub := -1
var winter_attack_paths: Dictionary = {}
var attack_paths: AttackPaths
var weapon_masks: Array[PackedByteArray] = []
var weapon_distances := PackedByteArray()


func open(handoff: Dictionary, _combat: Dictionary = {}, raw := "") -> bool:
	return _open_scene(handoff,raw,0)


func _open_scene(handoff: Dictionary, raw: String, floor_id: int) -> bool:
	abyss_route_cache.clear()
	var winter: int=Winter.DATES.find_key(handoff.get("date")) if handoff.get("date") in Winter.DATES.values() else 0
	var eleven: bool=handoff.get("date")==[9,5] and handoff.get("prepared",{}).get("adventure_id")==11
	var january_root: int=handoff.get("prepared",{}).get("adventure_id",0) if handoff.get("date")==[13,5] else 0
	var january: bool=january_root in [37,48]
	var january_id: int=floor_id if floor_id else january_root
	var january_rows:=January.manifest(january_root) if january else {}
	if january and not january_rows.has(str(january_id)):return false
	if january and january_native_path and not January.search_settings(january_id).has(str(january_id)):return false
	if january and (january_root==37 or january_native_path) and not January.load_movement():return false
	var october: bool=handoff.get("date")==[10,1] and handoff.get("prepared",{}).get("adventure_id")==33
	var early: bool=handoff.get("date") in [[4,1],[4,2],[4,3]] and str(handoff.get("native_sha256","")).length()==64
	var early_id: int=handoff.date[1] if early else 0
	var native_january := winter==44 and str(handoff.get("native_sha256","")).length()==64
	if native_january and handoff.get("native_movement_version",1)>=2 and not January.load_movement():return false
	if not january and not early and not october and not eleven and winter==0 and handoff.get("date") not in [[5,1],[5,2],[5,3],[5,4],[5,5],[6,1],[6,2],[6,3],[6,4],[6,5],[7,1],[7,2],[7,3],[7,4],[7,5],[8,2],[8,3],[8,4],[8,5],[9,3],[9,4],[11,3],[12,1]]: return false
	var thirty_one: bool=handoff.date==[12,1]
	var native_december := thirty_one and str(handoff.get("native_sha256","")).length()==64
	var personal_orders:bool=handoff.get("native_equipped_skills",false) and (early or native_december or native_january)
	var forty_one: bool=handoff.date==[11,3]
	var twenty_four: bool=handoff["date"]==[9,4]
	var twenty_two: bool=handoff["date"]==[9,3]
	var thirty_five: bool=handoff["date"]==[8,5]
	var twenty_one: bool=handoff["date"]==[8,3]
	var august: bool=january or october or eleven or early or winter!=0 or thirty_one or forty_one or twenty_four or twenty_two or thirty_five or twenty_one or handoff["date"]==[8,2]
	var twenty: bool=handoff["date"]==[8,2]
	var august_training: bool=handoff["date"] in [[8,4],[8,5]]
	var expanded_training: bool=handoff["date"]==[7,5] or august_training
	var july: bool=handoff["date"][0]==7
	if not handoff.get("prepared") is Dictionary:return false
	var fourteen: bool=handoff["date"]==[7,4]
	var nine: bool=handoff["date"]==[7,3]
	var eighteen: bool=handoff["date"]==[7,1] and handoff["prepared"].get("adventure_id")==18
	var june_five: bool=handoff["date"] in [[6,5],[8,4]] or (july and not eighteen and not nine and not fourteen)
	var thirteen: bool=handoff["date"]==[6,4]
	var ten: bool=handoff["date"]==[6,3]
	var six: bool=handoff["date"]==[6,2]
	var four: bool=handoff["date"]==[6,1]
	var may_five: bool=handoff["date"]==[5,5]
	var seven: bool=handoff["date"]==[5,4]
	if floor_id and not january and (not fourteen or not FLOOR_HASH.has(floor_id)):return false
	if january and raw.is_empty():raw=January.catalog_text(january_id)
	elif floor_id and not january:raw=FileAccess.get_file_as_string("res://assets/school_dungeon_%d/catalog.json"%floor_id).replace(String.chr(13),"")
	if raw.is_empty():raw=FileAccess.get_file_as_string("res://assets/school_thirty_three/catalog.json" if october else "res://assets/school_eleven/catalog.json" if eleven else EARLY_CATALOGS[early_id] if early else "res://assets/school_winter_%d/catalog.json"%winter if winter else THIRTY_ONE_PATH if thirty_one else FORTY_ONE_PATH if forty_one else TWENTY_FOUR_PATH if twenty_four else TWENTY_TWO_PATH if twenty_two else THIRTY_FIVE_PATH if thirty_five else TWENTY_ONE_PATH if twenty_one else TWENTY_PATH if twenty else FOURTEEN_PATH if fourteen else NINE_PATH if nine else EIGHTEEN_PATH if eighteen else THIRTEEN_PATH if thirteen else TEN_PATH if ten else SIX_PATH if six else FOUR_PATH if four else SEVEN_PATH if seven else SOURCE_PATH).replace("\r\n","\n")
	if raw.sha256_text()!=(january_rows[str(january_id)].sha256 if january else FLOOR_HASH[floor_id] if floor_id else "b625081768394e049fd044c28930f871d9694cb60fee450ed3350fe165d5b976" if october else "6f17b0cb7b81b4d985b53f5bc2cca614790ce6a1b5ce9e559a65b1d9f93beb7c" if eleven else EARLY_SHAS[early_id] if early else WINTER_SHA[winter] if winter else THIRTY_ONE_SHA if thirty_one else FORTY_ONE_SHA if forty_one else TWENTY_FOUR_SHA if twenty_four else TWENTY_TWO_SHA if twenty_two else THIRTY_FIVE_SHA if thirty_five else TWENTY_ONE_SHA if twenty_one else TWENTY_SHA if twenty else FOURTEEN_SHA if fourteen else NINE_SHA if nine else EIGHTEEN_SHA if eighteen else THIRTEEN_SHA if thirteen else TEN_SHA if ten else SIX_SHA if six else FOUR_SHA if four else SEVEN_SHA if seven else SOURCE_SHA) or not handoff.get("supported",false) or not handoff.get("ready",false):return false
	if not handoff.get("prepared") is Dictionary or handoff.get("requested_states")!=[10,16] or handoff.get("round_cursor")!=1:return false
	var prepared: Dictionary=handoff["prepared"];var sid=prepared.get("adventure_id")
	if sid not in ([january_root] if january else [33] if october else [11] if eleven else [early_id] if early else [winter] if winter else [31] if thirty_one else [41] if forty_one else [24] if twenty_four else [22] if twenty_two else [35] if thirty_five else [21] if twenty_one else [20] if twenty else [14] if fourteen else [9] if nine else [18] if eighteen else [17] if june_five else [13] if thirteen else [10] if ten else [6] if six else [4] if four else [7] if seven else [8,17]) or prepared.get("round_count")!=1 or prepared.get("round_index")!=0:return false
	if not prepared.get("rounds") is Array or prepared["rounds"].size()!=1:return false
	var round_data: Dictionary=prepared["rounds"][0]
	var teachers=round_data.get("teacher_ids")
	if round_data.get("scene_id")!=sid:return false
	if january or early or native_january or native_december:
		if not teachers is Array or teachers.is_empty() or teachers.size()>5:return false
		for teacher in teachers:
			if teacher<101 or teacher>120 or teachers.count(teacher)!=1:return false
	elif may_five or four or six or ten or thirteen or eighteen or nine or fourteen or august or june_five:
		if not teachers is Array or teachers.is_empty() or teachers.size()>(5 if october or eleven or winter or august_training or twenty_two or twenty_four or forty_one or thirty_one else 4 if june_five or eighteen or nine or fourteen or august else 3):return false
		for teacher in teachers:
			if teacher not in ([101,107,110,112,113,115,116,118] if winter else [101,107,110,115,116,118] if thirty_one else [101,110,115,116,118] if october or eleven or august_training or twenty_two or twenty_four or forty_one else [101,110,115,118] if june_five or eighteen or nine or fourteen or august else [101,110,115]) or teachers.count(teacher)!=1:return false
	elif teachers not in ([[101],[110],[101,110],[110,101]] if seven else [[101]]):return false
	var ids: Array=round_data.get("student_ids",[])
	if ids.is_empty() or ids.size()>(20 if january or early or october or eleven or native_december else 25 if winter else 17 if thirty_one else 15 if forty_one else 11 if thirty_five or twenty_two or twenty_four else 10 if august or expanded_training else 8 if fourteen or nine or eighteen or june_five or six or ten or thirteen else 7 if four else 6 if may_five else 5 if seven else 4) or not handoff.get("participants") is Array or not handoff.get("growth") is Array:return false
	if ids.size()!=handoff["participants"].size() or ids.size()!=handoff["growth"].size():return false
	var source: Dictionary=Limits._source_numbers(JSON.parse_string(raw))
	if floor_id:sid=floor_id
	if january and not January.hydrate(source,january_root,sid,january_rows):return false
	var next_catalog: Dictionary=source["scenes"][str(sid)].duplicate(true)
	if january:
		var strike_source:=preload("res://sim/school_january_strike.gd").catalog()
		if strike_source.is_empty():return false
		next_catalog.spells.rows["2"]=strike_source.row
		var skill_source:=January.skill_catalog()
		if skill_source.is_empty():return false
		for key in ["55","75"]:next_catalog.spells.rows[key]=skill_source[key]
		var recovery_source:=January.recovery_catalog()
		if recovery_source.is_empty():return false
		next_catalog.spells.rows["48"]=recovery_source["48"]
	if four or six or ten or thirteen or eighteen or nine or fourteen or august:source["attack_rules"]["bow189_hex"]=next_catalog["bow189_hex"]
	if june_five and not _add_june_five_players(next_catalog,source):return false
	if (expanded_training or august) and not (january or early or october or eleven or winter or forty_one or thirty_one) and not _add_july_five_players(next_catalog,source):return false
	if may_five and not _add_may_five_players(next_catalog,source):return false
	var identity: Dictionary=Adventures.mission_rules(january_root).get("scene",{}) if january else Adventures.mission_rules(33).get("scene",{}) if october else Adventures.mission_rules(11).get("scene",{}) if eleven else Native.SCENES[early_id] if early else Winter.mission_rules(sid).get("scene",{}) if winter else Adventures.mission_rules(31).get("scene",{}) if thirty_one else Adventures.mission_rules(41).get("scene",{}) if forty_one else Adventures.twenty_four_rules().get("scene",{}) if twenty_four else Adventures.twenty_two_rules().get("scene",{}) if twenty_two else Adventures.thirty_five_rules().get("scene",{}) if thirty_five else Adventures.twenty_one_rules().get("scene",{}) if twenty_one else Adventures.twenty_rules().get("scene",{}) if twenty else Adventures.fourteen_rules().get("scene",{}) if fourteen else Adventures.nine_rules().get("scene",{}) if nine else Adventures.eighteen_rules().get("scene",{}) if eighteen else Adventures.thirteen_rules().get("scene",{}) if thirteen else Adventures.ten_rules().get("scene",{}) if ten else Adventures.six_rules().get("scene",{}) if six else Adventures.four_rules().get("scene",{}) if four else Adventures.seven_rules().get("scene",{}) if seven else Adventures.rules().get("scenes",{}).get(str(sid),{})
	if identity.is_empty() or handoff.get("scene")!=identity:return false
	if october and not ThirtyThree.load_search(next_catalog):return false
	var candidates: Array[Dictionary]=[];var seen := {}
	var promoted_jobs: Dictionary={}
	for id in ids:
		if not (native_january or native_december) and not next_catalog["player_skins"].has(str(id)):return false
		if seen.has(id):return false
		seen[id]=true
		var p: Array=handoff["participants"].filter(func(v):return v.get("character_id")==id)
		var g: Array=handoff["growth"].filter(func(v):return v.get("character_id")==id)
		if p.size()!=1 or g.size()!=1:return false
		var unlocked_job := 0
		if january or eleven or october or winter or forty_one or thirty_one:
			var original_skin := String(next_catalog.player_skins.get(str(id),""))
			var job_id: int=p[0].get("job",0)
			if job_id!=original_skin.trim_prefix("job").get_slice("_v",0).to_int():
				var flags=p[0].get("unlock_flags",[])
				if not Limits._numbers(flags,30,0,1) or job_id<1 or job_id>30 or (not native_december and flags[job_id-1]!=1):return false
				if promoted_jobs.is_empty():
					var jobs_raw := FileAccess.get_file_as_string("res://assets/school_winter_jobs/catalog.json").replace(String.chr(13),"")
					if jobs_raw.sha256_text()!=WINTER_JOBS_SHA:return false
					promoted_jobs=Limits._source_numbers(JSON.parse_string(jobs_raw))
				var skin_key: String=promoted_jobs.player_jobs.get(str(id),{}).get(str(job_id),"")
				if not promoted_jobs.skins.has(skin_key) or not promoted_jobs.jobs.has(str(job_id)):return false
				next_catalog.player_skins[str(id)]=skin_key
				if not source.skins.has(skin_key):source.skins[skin_key]=promoted_jobs.skins[skin_key]
				source.attack_rules.jobs[str(job_id)]=promoted_jobs.jobs[str(job_id)]
				unlocked_job=job_id
		var unit := PlayerUnits.project(p[0],g[0],source["attack_rules"],forty_one,thirty_one,january or eleven or october or winter!=0 or early or native_december,unlocked_job,early or native_january or native_december,january or native_december)
		if unit.is_empty():return false
		if (january or winter or forty_one or thirty_one) and not _attach_personal_actions(source.skins[next_catalog.player_skins[str(id)]],unit):return false
		unit.merge({"instance_id":id,"skin_key":next_catalog["player_skins"][str(id)],"controllable":true,"category":0,
			"side":0,"source_state":1,"death_counted":false,"facing":"N","path":[],"destination":Vector2i(-1,-1),
			"move_started_frame":-100000,"visual":"idle","visual_started_frame":0,"target":-1,"dead_at":-1})
		if four or six or ten or thirteen or eighteen or nine or fourteen or august:
			var job := String(source["attack_rules"]["jobs"][str(unit["job"])]["job_hex"]).hex_decode()
			var attr: Array=unit["input"]["attributes"]
			if eighteen or nine or fourteen or august:
				var weapon := String(source["attack_rules"]["jobs"][str(unit["job"])]["attack_hex"]).hex_decode()
				unit["normal_heal"]=weapon.decode_u16(2)==5
			if thirteen:unit["family_bit"]=1 << (int(job[2])-1)
			unit["recovery"]=[clampi(int(job.decode_u16(8)-attr[5]-attr[0]*0.5),30,999),
				clampi(int(job.decode_u16(12)-attr[6]-attr[3]*0.5),30,999)]
			if january and unit.input.equipped_items.any(func(i):return i!=0):
				var gear:=preload("res://sim/school_january_gear.gd").modifiers(unit.input.equipped_items)
				if not gear.is_empty():unit.recovery[0]=clampi(int(job.decode_u16(8)-attr[5]-attr[0]*0.5)-gear.recovery,30,999)
			unit["recovery_clock"]=[0,0]
		candidates.append(unit)
	var width := 128 if october or fourteen or twenty_one or forty_one else 96 if sid in [2,7,10,13,17,24,31] else 64;var height := 192 if october or eleven or fourteen or twenty_one or forty_one else 144 if sid in [2,7,10,13,17,24] else 96
	if january:
		width=next_catalog.dimensions[0]
		height=next_catalog.dimensions[1]
	elif winter:
		width=next_catalog.cell_size[0]
		height=next_catalog.cell_size[1]
	var blocked := {}
	for actor in next_catalog["actors"]:
		if actor["state"]==1:blocked[Vector2i(actor["cell"][0],actor["cell"][1])]=true
	var rotation := 0
	for unit in candidates:
		rotation=(rotation+1)%5;var permutation := [0,1,2,3,4]
		for i in rotation*3:
			var first: int=permutation[0];permutation[0]=permutation[i%5];permutation[i%5]=first
		var found := false
		for i in next_catalog["formation_grid"].size():
			var row: Array=next_catalog["formation_grid"][(i/5)*5+permutation[i%5]]
			var cell := Vector2i(next_catalog["origin"][0]+row[0],next_catalog["origin"][1]+row[1])
			if row[2]>next_catalog["formation_radius"] or cell.x<0 or cell.y<0 or cell.x>=width or cell.y>=height or blocked.has(cell):continue
			if next_catalog["passability"][unit["movement_type"]][cell.y*width+cell.x]==0:continue
			unit["cell"]=cell;unit["from_cell"]=cell;blocked[cell]=true;found=true;break
		if not found:return false
	var rules_raw := FileAccess.get_file_as_string(SCENES_PATH).replace("\r\n","\n")
	if rules_raw.sha256_text()!=SCENES_SHA:return false
	var rules: Dictionary=Limits._source_numbers(JSON.parse_string(rules_raw))
	if rules.get("source_image_sha256")!=Limits.SOURCE_SHA or (next_catalog if (seven or four or six or ten or thirteen or eighteen or nine or fourteen or august) else rules["scenes"][str(sid)])["script_sha256"]!=(january_rows[str(sid)].script_sha256 if january else FLOOR_SCRIPT_SHA[floor_id] if floor_id else identity["script_sha256"]):return false
	var wave_raw := FileAccess.get_file_as_string(REINFORCEMENTS_PATH).replace("\r\n","\n")
	if wave_raw.sha256_text()!=REINFORCEMENTS_SHA:return false
	var wave: Dictionary=JSON.parse_string(wave_raw)
	var mask := String(wave["capture_mask"]["hex"]).hex_decode()
	if mask.size()!=121:return false
	close()
	january_active=january
	shared_skills=personal_orders
	ward_impacts=(personal_orders or not handoff.has("native_sha256")) and handoff.get("ward_impacts",false)
	student_attack_timeline=early and handoff.get("student_attack_timeline",false)
	cast_timeline=personal_orders and handoff.get("cast_timeline",false)
	if native_january and handoff.get("native_movement_version",1)>=3:
		map44_movement=Map44Move.new()
		player_ground_orders=map44_movement
		if handoff.native_movement_version>=8:opening_patrol=Map44Patrol.new()
		if handoff.native_movement_version>=5:map44_attack=Map44Attack.new()
		if not map44_movement.regions.load_map44():return false
	var shared_orders:bool=handoff.get("native_ground_orders",false)
	if shared_orders:
		if not (early or native_december or native_january) or not January.load_movement():return false
		if not player_ground_orders:player_ground_orders=Map44Move.new(86)
		if not player_ground_orders.regions.load_scene(sid,Vector2i(width,height)):return false
	if early_id==1:
		one_mission=OneBattle.new()
		one_mission.patrols=handoff.get("map01_patrol",false)
		one_mission.student_ai=one_mission.patrols and handoff.get("map01_student_ai",false)
		if one_mission.patrols and not January.load_movement():return false
		if one_mission.patrols and handoff.get("map01_ground_orders",false):
			if not shared_orders:
				player_ground_orders=Map44Move.new(86)
				if not player_ground_orders.regions.load_map01():return false
			player_ground_orders.check_entered_waypoints=handoff.get("map01_waypoint_checks",false)
			player_ground_orders.keep_coarse_replacement=handoff.get("map01_coarse_replacement",false)
			for student in candidates:student.facing="S"
	if shared_skills or (one_mission and one_mission.patrols):next_catalog.spells.rows["29"]=RESTORE_ROW
	var first_ai:bool=one_mission!=null and one_mission.student_ai
	var native_ai:bool=handoff.get("native_student_strategy",false) and (early_id!=1 or first_ai)
	if first_ai or native_ai or not handoff.has("native_sha256"):
		student_orders=StudentStrategy.new()
		student_orders.modern=native_ai or not handoff.has("native_sha256")
		# MAP44's default stationary search is governed by its original slot clocks.
		student_orders.use_default=first_ai or (native_ai and not native_january)
	if early_id==2:
		two_mission=TwoBattle.new()
		if handoff.get("map02_guard_search",false) and not two_mission.load_guard_search():return false
	scene_id=sid;field_width=width;field_height=height;catalog=next_catalog
	catalog["skins"]=source["skins"];combat_rules=source["attack_rules"]
	attack_paths=AttackPaths.new(width,height,catalog["passability"])
	if august or floor_id:
		# 477AD9 -> 47BED0 asks 43C1D0 for the MAPCOM mask at the
		# attack radius. For example (3,1) is in range of a melee weapon.
		weapon_distances.resize(33*33)
		weapon_distances.fill(255)
		for reach in range(33):
			var reach_mask := String(catalog.spells.masks[str(reach)]).hex_decode()
			weapon_masks.append(reach_mask)
			for dy in range(reach+1):
				for dx in range(reach+1):
					var index := dy*33+dx
					if weapon_distances[index]==255 and reach_mask[(dy+reach)*(2*reach+1)+dx+reach]!=0:weapon_distances[index]=reach
	units=candidates;departure=handoff.duplicate(true);_participant_ids=ids.duplicate()
	for actor in catalog["actors"]:
		reserves[actor["instance_id"]]=actor.duplicate(true)
		if actor["state"]!=1:continue
		var unit := _actor_unit(actor,Vector2i(actor["cell"][0],actor["cell"][1]))
		units.append(unit);source_actors[actor["instance_id"]]=actor.duplicate(true)
	for mode in range(5):
		var map := SchoolMap.new();map.cell_w=width;map.cell_h=height
		var zeros := [];zeros.resize(width*height);zeros.fill(0)
		map._layers={"terrain":catalog["passability"][mode].duplicate(),"variant":zeros,"object":zeros};_maps.append(map)
	_capture_mask=mask
	scene_scripts=(next_catalog if (seven or four or six or ten or thirteen or eighteen or nine or fourteen or august) else rules["scenes"][str(sid)])["scripts"].duplicate(true);spawn_points=rules["scene17_repeat_rows"]
	_opening_pages=_pages(1);_opening_index=0;_ending_phase="opening"
	ready=true;selected_id=ids[0];reason="opening";_placement_rotation=rotation
	if one_mission and one_mission.student_ai and player_ground_orders and handoff.get("map01_route_patrol",false):
		one_mission.route_patrol=preload("res://sim/school_map01_patrol.gd").new()
		one_mission.route_patrol.start(self)
	if two_mission and handoff.get("map02_roam",false):
		two_mission.patrol=two_mission.Patrol.new()
		two_mission.patrol.start(self)
	if opening_patrol and handoff.native_movement_version>=11:
		rng=opening_patrol.rolls
	else:
		rng=RandomNumberGenerator.new()
		rng.seed=20261115+sid
	remaining_ticks=int(String(next_catalog["configuration_hex"]).hex_decode()[16])*3600 if january or eleven or sid==16 or early or winter in [32,44,29] or thirteen or nine or twenty_two or forty_one or thirty_one else 36000 if four else 108000 if sid==8 else -1;_initial_enemies=enemies().size()
	for id in ids:_battle_stats[id]={"character_id":id,"count_field_aa":0,"contribution_field_ac":0,"status_field_ae":0}
	if october:
		siege=ThirtyThree.new()
		siege.start(self)
	if eleven:
		eleven_mission=ElevenBattle.new()
		eleven_mission.start(self)
	if thirty_five:
		_ending_phase="active"
		reason="ready"
	if winter:
		siege=Winter.new()
		siege.start(self)
	if thirty_one:
		siege=ThirtyOne.new()
		siege.start(self)
	if forty_one:
		siege=FortyOne.new()
		siege.start(self)
	if twenty_four:
		siege=TwentyFour.new()
		siege.start(self)
	if twenty_one:
		siege=TwentyOne.new()
		siege.start(self)
		_ending_phase="active"
		reason="ready"
	if january or fourteen:
		dungeon=Dungeon.new()
		dungeon.start(self)
		if january:
			if january_root==48:
				january_deep=load("res://sim/school_forty_eight_dungeon.gd").new()
				january_deep.start(self)
			if _opening_pages.is_empty():
				_ending_phase="active"
				reason="ready"
	if eighteen:
		castle=Castle.new()
		castle.start(self)
	if thirteen:
		prayer=Prayer.new()
		prayer.start(self)
	if ten:
		escort_route=TenEscort.new()
		escort_route.start(self)
	if seven:event_rng.seed=20261119+sid
	if sid in [7,8,13]:
		for cmd in scene_scripts[0]["commands"]:
			var v: Array=cmd.get("values",[])
			if seven and cmd["opcode"]==124 and v.size()==4 and v[2]==20:recurring_events.append({"at":v[3]})
			if cmd["opcode"]==136 and v.size()==7 and v[0]==28:timers.append({"at":v[1],"slot":v[2],"group":v[3],"center":Vector2i(v[4],v[5]),"radius":v[6]})
	elif sid==17:
		for at in [36000,39600,43200,46800]:timers.append({"at":at,"repeat":true})
		for row in [[10800,5,5],[21600,4,7],[25200,3,10]]:timers.append({"at":row[0],"group":row[1],"ai_parameter":row[2]})
	return true


static func _add_june_five_players(scene: Dictionary, source: Dictionary) -> bool:
	var raw := FileAccess.get_file_as_string(THIRTEEN_PATH).replace("\r\n","\n")
	if raw.sha256_text()!=THIRTEEN_SHA:return false
	var previous: Dictionary=Limits._source_numbers(JSON.parse_string(raw))
	var field: Dictionary=previous["scenes"]["13"]
	scene["player_skins"].merge(field["player_skins"])
	for key in field["player_skins"].values():
		if not source["skins"].has(key):source["skins"][key]=previous["skins"][key]
	source["attack_rules"]["jobs"].merge(previous["attack_rules"]["jobs"])
	source["attack_rules"]["bow189_hex"]=field["bow189_hex"]
	return true


static func _add_july_five_players(scene: Dictionary, source: Dictionary) -> bool:
	var raw := FileAccess.get_file_as_string(JULY_FIVE_PATH).replace("\r\n","\n")
	if raw.sha256_text()!=JULY_FIVE_SHA:return false
	var recruits: Dictionary=Limits._source_numbers(JSON.parse_string(raw))
	scene.player_skins.merge(recruits.player_skins)
	source.skins.merge(recruits.skins)
	source.attack_rules.jobs.merge(recruits.jobs)
	return true


static func _add_may_five_players(scene: Dictionary, source: Dictionary) -> bool:
	var seven_raw := FileAccess.get_file_as_string(SEVEN_PATH).replace("\r\n","\n")
	var job_raw := FileAccess.get_file_as_string("res://data/school_may_five_sortie_job.json").replace("\r\n","\n")
	if seven_raw.sha256_text()!=SEVEN_SHA or job_raw.sha256_text()!=MAY_FIVE_JOB_SHA:return false
	var seven: Dictionary=Limits._source_numbers(JSON.parse_string(seven_raw))
	var escort: Dictionary=seven["scenes"]["7"]
	var skin_keys := {"8":escort["player_skins"]["8"]}
	for actor in escort["actors"]:
		if actor["character_id"]==6:skin_keys["6"]=actor["skin_key"]
	if not skin_keys.has("6"):return false
	scene["player_skins"].merge(skin_keys)
	for key in skin_keys.values():source["skins"][key]=seven["skins"][key]
	source["attack_rules"]["jobs"]["2"]=Limits._source_numbers(JSON.parse_string(job_raw))
	source["attack_rules"]["jobs"]["8"]=seven["attack_rules"]["jobs"]["8"]
	return true


func _distance(a: Dictionary, b: Dictionary) -> int:
	if (january_active or scene_id in [1,2,3,11,15,16,20,21,22,24,29,31,32,33,35,41,44,45]):
		var delta: Vector2i=(a.cell-b.cell).abs()
		if delta.x<=32 and delta.y<=32 and weapon_distances[delta.y*33+delta.x]!=255:
			return weapon_distances[delta.y*33+delta.x]
	elif student_orders and a.get("ai_target",-1)==b.instance_id:
		# Older postbattle catalogs contain just the masks needed for their
		# scripted spells. Individual orders use MAPCOM's complete range table.
		for reach in 33:
			if student_orders._in_mask(self,a.cell,b.cell,reach):return reach
	return super._distance(a,b)


func _route_units(mover: Dictionary) -> Array:
	if (not january_active and scene_id not in [1,2,3,11,15,16,20,21,22,24,29,31,32,33,35,41,44,45]):return units
	# 47E02A resolves an occupied cell. 47E05A permits same-side
	# traversal, and 47E0AD keeps full speed past a stationary gate.
	return units.filter(func(u):return u.side!=mover.side)


func _navigation_path(unit: Dictionary,destination: Vector2i,blocked: Dictionary) -> Array[Vector2i]:
	if player_ground_orders and planning_move==unit.instance_id:
		if _allow_blocked_terrain_order(unit,destination) and not walkable(destination,unit.movement_type):
			planned_move=player_ground_orders.blocked_plan(self,unit,destination)
		else:
			planned_move=player_ground_orders.plan(self,unit,destination,blocked)
		if planned_move.is_empty():return []
		return planned_move.path
	if _uses_projected_movement():
		if scene_id>=48 or map44_movement:return _abyss_navigation_path(unit,destination,blocked)
		return January.Path.find(catalog.passability[unit.movement_type],field_width,field_height,unit.cell,destination,blocked)
	return super._navigation_path(unit,destination,blocked)


# Repeated pursuit can ask for an identical long path on every tick.
var abyss_route_cache: Dictionary={}

func _abyss_navigation_path(unit:Dictionary,goal:Vector2i,blocked:Dictionary) -> Array[Vector2i]:
	var cached:Dictionary=abyss_route_cache.get(unit.instance_id,{})
	if not cached.is_empty() and cached.start==unit.cell and cached.goal==goal and cached.mode==unit.movement_type and cached.blocked==blocked:
		return cached.path.duplicate()
	var path:=January.Path.find(catalog.passability[unit.movement_type],field_width,field_height,unit.cell,goal,blocked)
	abyss_route_cache[unit.instance_id]={"start":unit.cell,"goal":goal,"mode":unit.movement_type,"blocked":blocked,"path":path.duplicate()}
	return path


func _adjacent_step(from: Vector2i,to: Vector2i) -> bool:
	if _uses_projected_movement():return from!=to and from.distance_squared_to(to)<=2
	return super._adjacent_step(from,to)


func _uses_projected_movement() -> bool:
	return (january_active and january_native_path) or (scene_id==44 and departure.get("native_movement_version",1)>=2)


func _movement_due(unit: Dictionary, interval: int) -> bool:
	if opening_patrol and departure.native_movement_version>=26 and Map44Patrol.PERIODS.has(unit.instance_id) and unit.target>=0 and not unit.path.is_empty():
		# A pursuit step turns the actor before its center crosses the tile boundary.
		_face(unit,{"cell":unit.path[0]})
	if _uses_projected_movement():return January.projected_movement_due(self,unit)
	if (one_mission and one_mission.patrols) or (january_active and scene_id<=40):return January.movement_due(self,unit)
	return super._movement_due(unit,interval)


func _wait_for_occupant(mover: Dictionary, cell: Vector2i) -> bool:
	if _uses_projected_movement() or (january_active and scene_id<=40):return false
	if (not january_active and scene_id not in [1,2,3,11,15,16,20,21,22,24,29,31,32,33,35,41,44,45]) or (frame/int(catalog.interaction.move_interval))%2==0:return false
	for u in units:
		if u.instance_id!=mover.instance_id and u.cell==cell and u.side==mover.side and u.limits.hp>0:
			if mover.combat.movement_rate<=u.combat.movement_rate:return true
	return false


func _inactive_student(unit: Dictionary) -> bool:
	return departure.get("native_movement_version",0)>=40 and unit.get("controllable",false) and unit.side<4 and unit.character_id in range(1,46) and unit.source_state!=1


func _blocked(identity: int) -> Dictionary:
	if (not january_active and scene_id not in [1,2,3,11,15,16,20,21,22,24,29,31,32,33,35,41,44,45]):return super._blocked(identity)
	var mover:=find_unit(identity)
	if mover.is_empty():return super._blocked(identity)
	var blocked := {}
	for u in _route_units(mover):
		if u.instance_id!=identity and u.limits.hp>0 and not _inactive_student(u):blocked[u.cell]=true
	return blocked


static func _attach_personal_actions(skin: Dictionary,unit: Dictionary) -> bool:
	for skill in unit.input.equipped_skills:
		if skill not in [2,11,20,31,48,55,57,59,75] or skin.actions.has(str(skill)+"_cast"):continue
		if _personal_skin_catalog.is_empty():
			var raw:=FileAccess.get_file_as_string("res://assets/school_personal_skills/catalog.json").replace(String.chr(13),"")
			if raw.sha256_text()!=PERSONAL_SKIN_SHA:return false
			_personal_skin_catalog=Limits._source_numbers(JSON.parse_string(raw))
		var chart:Dictionary=_personal_skin_catalog.jobs.get(str(unit.job),{})
		var poses:Array=chart.get("skills",{}).get(str(59 if skill==75 else skill),[]) # Both original 611538 rows select actions 12/21/15.
		if skill==2:poses=[11,30,14]
		if skill in [48,55]:poses=[12,23,15]
		if poses.size()!=3:return false
		var key:="job%d_v%d"%[unit.job,skin.palette_variant]
		skin.frames.merge(_personal_skin_catalog.frames[key])
		if skill==2:
			var strike:=preload("res://sim/school_january_strike.gd").catalog()
			skin.frames.merge(strike.frames[key])
			for index in 3:
				var stage:String=["cast","attack","recover"][index]
				skin.actions["2_"+stage]=strike.actions[strike.action_index[key]][str(poses[index])]
			continue
		var extra:Dictionary=January.recovery_catalog() if skill==48 else January.skill_catalog() if skill==55 else {}
		if not extra.is_empty():skin.frames.merge(extra.frames[key])
		for index in poses.size():
			var stage: String=["cast","attack","recover"][index]
			skin.actions[str(skill)+"_"+stage]=extra.jobs[str(unit.job)] if not extra.is_empty() and index==1 else chart.actions[str(poses[index])]
	return true


# Original phase 22 completes before the trailing bow frames (attack 106).
const BOW_RELEASE_CLOCKS := 12

func _start_attack(unit: Dictionary,target: Dictionary) -> void:
	if opening_patrol:opening_patrol.locked.erase(unit.instance_id)
	if opening_patrol and departure.native_movement_version>=69 and unit.controllable:unit.attacked_enemy=target.instance_id
	super._start_attack(unit,target)
	if student_attack_timeline and unit.controllable:
		var actions: Dictionary=catalog.skins[unit.skin_key].actions
		var duration:=_release_duration(actions.get("basic_attack",{}),unit.facing)
		if unit.combat.attack_id==106:duration=BOW_RELEASE_CLOCKS
		if duration>0:
			var row:=String(combat_rules.jobs[str(unit.job)].attack_hex).hex_decode()
			var attack: Dictionary=phases[unit.instance_id]
			attack.committed_action=true
			# Enter the action and initialise its counters before releasing.
			var prepare:=row.decode_s16(10)
			attack.gauge_prepare=prepare
			attack.deadline=frame+2+ceili(prepare/2.0)
			if prepare==0:unit.visual="idle"
			attack.release_frames=ceili(duration/2.0)
			attack.recover_frames=maxi(1,ceili(row.decode_s16(14)/2.0))
	if not january_active and scene_id not in Winter.DATES:return
	# 477980 phase 20 gets preparation and recovery from record +32h/+34h.
	# Phase 22 waits for the release clip before phase 23 counts down recovery.
	var prepare: int
	if unit.controllable:
		prepare=String(combat_rules.jobs[str(unit.job)].attack_hex).hex_decode().decode_s16(10)
	else:
		prepare=String(source_actors[unit.instance_id].record_hex).hex_decode().decode_s16(50)
	var phase: Dictionary=phases[unit.instance_id]
	# 477980 only rechecks the target before phase 14h; the started action
	# proceeds through release and recovery even when its hit defeats the target.
	if map44_attack and unit.combat.attack_id==442 and unit.side==5:
		phase.release_frames=ceili(Map44Attack.COMPLETION_TICK/2.0)
	# Original January role 14 action 6 stays in phase 22 for 53 tactical ticks.
	if opening_patrol and departure.native_movement_version>=34 and unit.controllable and unit.combat.attack_id==105:
		phase.release_frames=ceili(53/2.0)
	if opening_patrol and departure.native_movement_version>=80 and unit.controllable and unit.combat.attack_id==106:
		phase.release_frames=ceili(BOW_RELEASE_CLOCKS/2.0)
	phase.committed_action=true
	phase.deadline=frame+maxi(1,ceili(prepare/2.0))
	if unit.has("notification_clock"):
		# Action 19 requests action 6 before the receiver starts its attack.
		if unit.notification_clock==elapsed:phase.deadline+=1
		if unit.has("notified_clock"):
			phase.notified_release_clock=unit.notified_clock+3
			if unit.has("next_notified_release"):
				phase.notified_release_clock=maxi(phase.notified_release_clock,unit.get("next_notified_release",-1))
			phase.deadline=maxi(phase.deadline,frame+1+ceili((phase.notified_release_clock-elapsed)/2.0))
			if departure.native_movement_version>=85 and unit.notified_clock+3<unit.get("next_notified_release",-1) and phase.notified_release_clock in [elapsed-1,elapsed]:
				# Recovery already accounts for the guard transition and preparation.
				phase.deadline=frame+1
			unit.erase("notified_clock")
		phase.notified_attack=true
		unit.erase("notification_clock")
	if opening_patrol and departure.native_movement_version>=68 and unit.get("notified_enemy",-1)==target.instance_id:
		phase.notified_attack=true
		# Native phase 22 ends 26 clocks after skill 108, 47 after 109/110.
		match unit.combat.attack_id:
			108:phase.release_frames=13
			109,110:phase.release_frames=24
		if departure.native_movement_version>=72 and unit.combat.attack_id==108 and unit.get("last_release_enemy",-1)==target.instance_id:
			# 25 native animation clocks, 120 recovery clocks and four action transitions.
			var due:int=unit.last_release_clock+149
			if due>=elapsed-1:
				phase.notified_release_clock=due
				phase.deadline=maxi(phase.deadline,frame+1+ceili((due-elapsed)/2.0))
	if opening_patrol and departure.native_movement_version>=25 and unit.combat.attack_id==442 and opening_patrol.next_search.has(unit.instance_id) and not Map44Patrol.PERIODS.has(unit.instance_id):
		# The in-range transition and the return to guard each pause the search counter.
		opening_patrol.next_search[unit.instance_id]+=2
		if opening_patrol.range_entry.has(unit.instance_id):
			var entry:Array=opening_patrol.range_entry[unit.instance_id]
			opening_patrol.range_entry.erase(unit.instance_id)
			if entry[0]==target.instance_id and absi(elapsed-entry[1])<=3:
				phase.animation_clock=entry[1]
		if opening_patrol.close_request.has(unit.instance_id):
			# Action 6 enters phase 10, then 20, then the release animation.
			var start:int=opening_patrol.close_request[unit.instance_id]+3+prepare
			opening_patrol.close_request.erase(unit.instance_id)
			phase.animation_clock=start
			phase.deadline=frame+1+maxi(0,ceili((start-elapsed)/2.0))
	if opening_patrol and departure.native_movement_version>=11 and unit.combat.attack_id==489:
		phase.deadline+=2
		if departure.native_movement_version>=23 and unit.instance_id in opening_patrol.ordered:
			# The gate attack releases on the first tactical clock of its deadline frame.
			phase.release_clock=elapsed+2*(phase.deadline-frame)-3
	phase.recover_frames=maxi(1,ceili(unit.combat.cast_ticks/2.0))


func _paths_for(unit: Dictionary) -> AttackPaths:
	if not january_active and scene_id not in [1,2,3] and scene_id not in Winter.DATES:return attack_paths
	# Allies may cross each other. Keep the reverse BFS fields for each distinct
	# opposing occupancy instead of invalidating them whenever the acting side changes.
	if not winter_attack_paths.has(unit.side):
		winter_attack_paths[unit.side]=AttackPaths.new(field_width,field_height,catalog.passability)
	return winter_attack_paths[unit.side]


func _january_range_path(unit: Dictionary,goal: Vector2i,reach: int,mask: PackedByteArray) -> Array[Vector2i]:
	var blocked:=_blocked(unit_key(unit))
	var path:=_navigation_path(unit,goal,blocked)
	var result: Array[Vector2i]=[]
	for cell in path:
		if not walkable(cell,unit.movement_type) or blocked.has(cell):break
		result.append(cell)
		var delta: Vector2i=(cell-goal).abs()
		if mask.is_empty():
			if delta.x+delta.y<=reach:break
		elif delta.x<=reach and delta.y<=reach and mask[(delta.y+reach)*(2*reach+1)+delta.x+reach]!=0:break
	return result


func _attack_path(unit: Dictionary, target: Dictionary) -> Array[Vector2i]:
	if student_orders and unit.get("ai_target",-1)==target.instance_id:
		var mode: int=unit.get("ai_strategy",StudentStrategy.STATIONARY)
		if mode>=StudentStrategy.STATIONARY:return []
		var reach: int=unit.combat.attack_range
		var route:=_paths_for(unit).route(unit.cell,target.cell,reach,unit.movement_type,_route_units(unit),student_orders.mask(self,reach))
		return student_orders.limit_chase(self,unit,route)
	if unit.get("student_guard_target",-1)==target.instance_id:return []
	# Original action 6 phase 18 holds position for MAP44 summon record +9F = 2.
	if opening_patrol and departure.native_movement_version>=21 and unit.character_id==324:return []
	var reach: int=unit.combat.attack_range
	var mask := weapon_masks[reach] if (january_active or scene_id in [1,2,3,11,15,16,20,21,22,24,29,31,32,33,35,41,44,45]) and reach<weapon_masks.size() else PackedByteArray()
	var wave_chase:bool=opening_patrol!=null and departure.native_movement_version>=55 and opening_patrol.is_wave_patrol(unit.instance_id)
	if opening_patrol and departure.native_movement_version>=28 and (wave_chase or Map44Patrol.PERIODS.has(unit.instance_id)):
		var id:int=unit.instance_id
		var current:Dictionary=map44_movement.orders.get(id,{})
		if current.get("pursuit",-1)==target.instance_id and not unit.path.is_empty():
			return unit.path
		if unit.has("resume_hit_candidate"):
			var candidate:=find_unit(unit.resume_hit_candidate)
			unit.erase("resume_hit_candidate")
			# 47CC90 validates the attacker's slot and sight mask before 47B210.
			# These first-wave units have AI +13h = 0, so the draw keeps their target.
			if not candidate.is_empty() and candidate.controllable and candidate.instance_id!=target.instance_id and _admitted(unit,candidate):
				var sight:int=reserves[id].vision
				var delta:Vector2i=(candidate.cell-unit.cell).abs()
				if delta.x<=sight and delta.y<=sight and weapon_masks[sight][(sight+delta.y)*(2*sight+1)+sight+delta.x]!=0:
					rng.randi()
		var goal:Vector2i=target.cell
		if not wave_chase:
			var route:=_january_range_path(unit,target.cell,reach,mask)
			if route.is_empty():return route
			goal=route.back()
		# Action 6 phase 12 shares the patrol's 476680 movement and rest cycle.
		var order:=map44_movement.plan(self,unit,goal,_blocked(id))
		if order.is_empty():return []
		if wave_chase and departure.native_movement_version>=62:
			# Action 6 selects its first local route after the entry delay.
			order.transitions[0]=map44_movement.regions.goals(unit.cell,goal,unit.movement_type,catalog.passability[unit.movement_type])
		order.merge({"pursuit":target.instance_id,"period":opening_patrol.periods[id],"walked":0,"rest":0})
		if unit.has("chase_delay"):
			order.delay=unit.chase_delay
			unit.erase("chase_delay")
		map44_movement.orders[id]=order
		return order.path
	if _uses_projected_movement():return _january_range_path(unit,target.cell,reach,mask)
	return _paths_for(unit).route(unit.cell,target.cell,reach,unit.movement_type,_route_units(unit),mask)


func _actor_unit(actor: Dictionary, cell: Vector2i) -> Dictionary:
	var unit := {"instance_id":actor["instance_id"],"character_id":actor["character_id"],"job":actor["job"],
		"movement_type":actor["movement_type"],"limits":actor["limits"].duplicate(true),"controllable":false,
		"category":6 if _capture_role(actor["character_id"]) else actor["category"],"skin_key":actor["skin_key"],"combat":actor["combat"].duplicate(true),
		"cell":cell,"from_cell":cell,"facing":"S","path":[],"destination":Vector2i(-1,-1),"move_started_frame":-100000,
		"visual":"idle","visual_started_frame":frame,"target":-1,"dead_at":-1}
	_apply_record_fields(unit,actor)
	if (january_active or scene_id in [1,2,3,4,6,9,10,11,13,14,15,16,18,20,21,22,24,29,31,32,33,35,41,44,45]):
		var record := String(actor["record_hex"]).hex_decode()
		unit["recovery"]=[record.decode_u16(24),record.decode_u16(30)]
		unit["recovery_clock"]=[0,0]
	if (january_active or scene_id in [11,15,16,20,21,22,24,29,31,32,33,41,44,45]):unit["patrol"]=String(actor["record_hex"]).hex_decode()[0xa2]
	if actor.has("source_ai_request"):
		unit["source_ai_request"]=actor["source_ai_request"].duplicate()
		if scene_id==21:unit["patrol"]=unit["source_ai_request"][1]
	return unit


static func _capture_role(role: int) -> bool:return role>=387 and role<=406


func _pages(sub: int, block := 0) -> Array:
	for row in scene_scripts:
		if row["block"]==block and row["sub"]==sub:return row["pages"].duplicate(true)
	return []


func opening_snapshot() -> Dictionary:
	return {"page_index":_opening_index,"page_count":_opening_pages.size(),
		"page":_opening_pages[_opening_index].duplicate(true) if _ending_phase=="opening" else [],
		"awaiting_confirmation":_ending_phase=="opening","completed":_opening_index==_opening_pages.size()}


func advance_opening(confirmed := false) -> bool:
	if not ready or _ending_phase!="opening" or not confirmed:return false
	_record_command([1,1]);_opening_index+=1
	if _opening_index==_opening_pages.size():_ending_phase="active";reason="ready"
	return true


func _advance_standby(unit: Dictionary, identity: int) -> bool:
	if two_mission and two_mission.patrol and two_mission.patrol.pursuit and two_mission.patrol.pursuit.active.has(identity):return true
	return super._advance_standby(unit,identity)

func _guard_target(unit: Dictionary) -> int:
	if two_mission and two_mission.patrol and two_mission.patrol.scanned.has(unit.instance_id):return unit.target
	if two_mission and not two_mission.guard_profiles.is_empty():return two_mission.guard_target(self,unit)
	if opening_patrol and departure.native_movement_version>=15 and unit.side==5 and opening_patrol.waits_after_target_loss(self,unit):return -1
	if opening_patrol and departure.native_movement_version>=49 and (unit.character_id==304 or opening_patrol.is_wave_patrol(unit.instance_id)) and unit.instance_id in opening_patrol.ordered:
		if opening_patrol.waiting.has(unit.instance_id):return -1
		var scan:int=opening_patrol.next_search.get(unit.instance_id,elapsed)
		var target:int=opening_patrol.guard_target(self,unit)
		if departure.native_movement_version>=55 and target>=0 and unit.target<0 and opening_patrol.is_wave_patrol(unit.instance_id):
			# A search on the second clock leaves the first patrol step intact.
			if departure.native_movement_version>=73 and posmod(elapsed-scan,Map44Patrol.SEARCH_PERIOD)==0:
				map44_movement._advance(self,unit,map44_movement.orders,1)
			unit.path=[]
			# Action 23 requests 6, enters phases 11 and 12, then takes its first step six clocks after acquisition.
			unit.chase_delay=7-posmod(elapsed-scan,Map44Patrol.SEARCH_PERIOD)
		return target
	if opening_patrol and departure.native_movement_version>=21 and unit.character_id==324:return opening_patrol.summon_target(self,unit)
	if opening_patrol and departure.native_movement_version>=16 and Map44Patrol.PERIODS.has(unit.instance_id):
		var scan:int=opening_patrol.next_search.get(unit.instance_id,elapsed)
		var target:int=opening_patrol.guard_target(self,unit)
		if departure.native_movement_version>=63 and target>=0 and unit.target<0:
			# Action 23 leaves the current patrol rest as soon as it requests action 6.
			unit.path=[]
			unit.chase_delay=7-posmod(elapsed-scan,Map44Patrol.SEARCH_PERIOD)
		return target
	if opening_patrol and departure.native_movement_version>=9 and unit.side==5 and unit.combat.attack_id==442 and unit.instance_id in opening_patrol.ordered:
		return opening_patrol.guard_target(self,unit)
	if _uses_projected_movement() and not _native_map44_targeting():return January.guard_target(self,unit)
	if scene_id==11:return eleven_mission.guards.guard_target(self,unit)
	if one_mission and one_mission.patrols:return unit.get("guard_target",-1)
	if scene_id==1 and one_mission.retreating and unit.side==5:return -1
	if (january_active or scene_id in [15,16]):return dungeon.patrol_driver.guard_target(self,unit)
	if scene_id==22:
		# 4750B0/4DA710 copy template+14h. Search 0 spans the field,
		# selector 9 compares absolute world coordinates (32x16 pixels/cell).
		var nearest := -1
		var best := 0x7fffffff
		for ally in controlled_units():
			if ally.source_state!=1 or ally.limits.hp<=0:continue
			var delta: Vector2i=(ally.cell-unit.cell).abs()
			var distance:=2*delta.x+delta.y
			if distance<best:
				nearest=ally.instance_id
				best=distance
		return nearest
	if scene_id==35:return -1 # TACTICSEXP: the training statues do not retaliate.
	if scene_id in [21,24,29,31,32,33,41,44,45]:return siege.guard_target(self,unit)
	return super._guard_target(unit)


func find_unit(identity: int) -> Dictionary:
	if siege!=null and siege.by_id.has(identity):return siege.by_id[identity]
	if identity<0:return {}
	return super.find_unit(identity)


func _update_captures() -> void:
	if scene_id in [21,24,29,31,32,33,41,44,45]:siege.refresh_positions(self)
	for object in units:
		if not _capture_role(object["character_id"]):continue
		if (january_active or scene_id in [9,14,15,16,20,21,22,24,29,31,32,41,44,45]) and (object.source_state!=1 or object.limits.hp<=0):continue
		if opening_patrol and departure.native_movement_version>=59 and object.instance_id in [1245,1246]:continue
		if object["capture_elapsed"]>=0:
			object["capture_elapsed"]+=1
			if object["capture_elapsed"]>=Progression.capture_transition_ticks(object["character_id"]):
				object["side"]=object["capture_target"];object["capture_hold"]=Progression.capture_hold_limit(object["side"])
				object["capture_elapsed"]=-1;object["capture_target"]=-1
				if scene_id in [21,24,29,31,32,33,41,44,45]:siege.capture_candidates.clear()
			continue
		var candidate:=_capture_candidate(object)
		if candidate<0:object["capture_hold"]=mini(object["capture_hold"]+1,Progression.capture_hold_limit(object["side"]))
		else:
			object["capture_hold"]-=1
			if object["side"]==7 or object["capture_hold"]<=0:object["capture_target"]=candidate;object["capture_elapsed"]=0


func _capture_candidate(object:Dictionary) -> int:
	var candidate: int
	if scene_id in [21,24,29,31,32,33,41,44,45] and siege.capture_candidates.has(object.instance_id):
		candidate=siege.capture_candidates[object.instance_id]
	else:
		var counts := [];counts.resize(16);counts.fill(0)
		for unit in units:
			if unit==object or unit["source_state"]!=1 or unit["side"]==7:continue
			var delta: Vector2i=(object["cell"]-unit["cell"]).abs()
			if delta.x<=5 and delta.y<=5 and _capture_mask[(delta.y+5)*11+delta.x+5]!=0:counts[unit["side"]]=(counts[unit["side"]]+1)%256
		candidate=Progression.capture_candidate(object["side"],counts)
		if scene_id in [21,24,29,31,32,33,41,44,45]:siege.capture_candidates[object.instance_id]=candidate
	if candidate==4 and object["side"]!=7:candidate=-1
	return candidate


func _summon_view(boss:Dictionary) -> int:
	if not _uses_projected_movement():return -1
	# 47F1D0 -> 4DDBB0 supplies record +2C, then 4807E0 clears
	# the temporary 43D530/43D5B0 placed-cell list once for the cast.
	return clampi(int(String(reserves[boss.instance_id].record_hex).hex_decode()[0x2c]),0,32)


func _select_free_cell(center:Vector2i,radius:int,mode:int,blocked:Dictionary) -> Vector2i:
	_placement_rotation=(_placement_rotation+1)%5
	var permutation := [0,1,2,3,4]
	for i in _placement_rotation*3:
		var first: int=permutation[0];permutation[0]=permutation[i%5];permutation[i%5]=first
	for i in catalog["formation_grid"].size():
		var row: Array=catalog["formation_grid"][(i/5)*5+permutation[i%5]];var cell := center+Vector2i(row[0],row[1])
		if row[2]>radius or not walkable(cell,mode) or blocked.has(cell):continue
		return cell
	return Vector2i(-1,-1)

func _activate(identity: int, center: Vector2i, radius: int,placement:Variant=null) -> bool:
	var old := find_unit(identity)
	if (january_active or scene_id in [4,9,10,14,15,16,20,21,24,29,31,32,41,44,45]) and not old.is_empty() and old["source_state"] not in [0,2]:return false
	if not reserves.has(identity) or (not old.is_empty() and old["source_state"] not in [0,2,3,4]):return false
	var actor: Dictionary=reserves[identity];var blocked:Dictionary=_blocked(identity) if placement==null else placement
	var cell:=_select_free_cell(center,radius,actor.movement_type,blocked)
	if cell.x>=0:
		if placement!=null:placement[cell]=true
		var next := _actor_unit(actor,cell);next["source_state"]=1
		if old.is_empty():units.append(next)
		else:
			if (january_active or scene_id in [4,9,10,14,15,16,20,21,24,29,31,32,41,44,45]):next["lives"]=old["lives"]
			old.clear();old.merge(next)
		for request in _pending_activations.duplicate():
			if request["identity"]==identity:_pending_activations.erase(request)
		if scene_id in [21,24,29,31,32,41,44,45]:
			siege.nearby.clear()
			siege.by_id[identity]=next if old.is_empty() else old
		source_actors[identity]=actor.duplicate(true);return true
	return false


func _spawn_group(group: int, center: Vector2i, radius: int, ai_parameter := -1, wave_clock := -1) -> void:
	if scene_id==44 and departure.get("native_movement_version",0)>=32:
		# 47FC60 clears the placement reservations once. 47FE70 visits the
		# reserve list in work-slot order within each faction (4 through 15).
		var occupied:Dictionary={}
		for unit in units:
			if unit.source_state==1:occupied[unit.cell]=true
		var slots_by_side:Dictionary={}
		for id in reserves:
			var record:=String(reserves[id].record_hex).hex_decode()
			if record[0x98]!=group:continue
			var old:=find_unit(id)
			var side:int=record[0xa4] if old.is_empty() else old.side
			if not slots_by_side.has(side):slots_by_side[side]=[]
			slots_by_side[side].append(id)
		for side in range(4,16):
			if not slots_by_side.has(side):continue
			slots_by_side[side].sort()
			for id in slots_by_side[side]:
				if _activate(id,center,radius,occupied) and wave_clock>=0 and departure.native_movement_version>=49:
					var actor:=find_unit(id)
					if departure.native_movement_version>=86 and actor.side==5 and actor.character_id==341 and Map44Patrol.WAVE_341_PERIODS.has(id):
						opening_patrol.periods[id]=Map44Patrol.WAVE_341_PERIODS[id]
					if actor.side==5 and (actor.character_id==304 or opening_patrol.is_wave_patrol(id)):
						if departure.native_movement_version>=50 and Map44Patrol.FIRST_WAVE_PERIODS.has(id):
							opening_patrol.periods[id]=Map44Patrol.FIRST_WAVE_PERIODS[id]
						opening_patrol._wait_again(id,wave_clock+60)
		if ai_parameter>=0:_set_group_ai(group,ai_parameter)
		return
	for id in reserves:
		var raw := String(reserves[id]["record_hex"]).hex_decode()
		if raw[0x98]==group and not _activate(id,center,radius):
			var old := find_unit(id)
			if (january_active or scene_id in [14,15,16,21,24,29,31,32,41,44,45]) and not old.is_empty() and old.source_state not in [0,2]:continue
			if (old.is_empty() or old["source_state"] in [0,2,3,4]) and not _pending_activations.any(func(r):return r["identity"]==id):
				_pending_activations.append({"identity":id,"center":center,"radius":radius})
	if ai_parameter>=0:_set_group_ai(group,ai_parameter)


func _set_group_ai(group: int, parameter: int) -> void:
	# Preserve source requests; pursuit cadence remains the declared local scheduler.
	var request := [0,0,parameter,1] if scene_id==9 else [0,parameter,1]
	for unit in units:
		if unit.get("group",0)==group:unit["source_ai_request"]=request.duplicate()
	for id in reserves:
		if String(reserves[id]["record_hex"]).hex_decode()[0x98]==group:reserves[id]["source_ai_request"]=request.duplicate()


func _update_summoner(boss:Dictionary,group:int,limit:int,interval:int) -> void:
	if opening_patrol and departure.native_movement_version>=12 and boss.character_id==448:
		opening_patrol.update_summoner(self,boss,group,limit,interval)
	else:
		super._update_summoner(boss,group,limit,interval)

func _update_summoning() -> void:
	# Elapsed source units advance by two at the explicitly local 30Hz scheduler.
	if opening_patrol:opening_patrol.advance(self)
	elapsed+=2
	if two_mission and two_mission.patrol:two_mission.patrol.advance(self)
	if scene_id!=1 and student_orders and (student_orders.use_default or student_orders.has_individual_order):student_orders.advance(self)
	if (january_active or scene_id in [1,2,3,4,6,9,10,11,13,14,15,16,18,20,21,22,24,29,31,32,33,35,41,44,45]):
		_update_recovery()
		_update_field_spell(field_spell)
		if not healing_spell.is_empty():_update_field_spell(healing_spell)
		for id in other_field_casts.keys():
			_update_field_spell(other_field_casts[id])
			if other_field_casts[id].is_empty():other_field_casts.erase(id)
		if departure.get("storm_impacts",false):sync_effects.advance_storm(self)
		if not pending_wards.is_empty():_advance_wards()
		if not healing_impacts.is_empty():_apply_healing_impacts()
		if scene_id in [22,24,29,31,32,33,35,41,44,45]:
			_update_aimed_skills()
			if scene_id==22:_advance_twenty()
			if scene_id in [24,29,31,32,33,41,44,45]:siege.advance(self)
			if opening_patrol and departure.native_movement_version>=33:opening_patrol.acquire_students(self)
			return
		if scene_id==11:
			eleven_mission.advance(self)
			return
		if scene_id==1:
			if not aimed_skills.is_empty() or not poisoned_statues.is_empty() or not sync_effects.arrow_targets.is_empty():_update_aimed_skills()
			one_mission.advance(self)
			return
		if (january_active or scene_id in [15,16]):
			_update_aimed_skills()
			dungeon.advance_lower_floor(self)
			if january_deep!=null:january_deep.advance(self)
			return
		if scene_id in [2,3,6]:
			if shared_skills and (not aimed_skills.is_empty() or not poisoned_statues.is_empty() or not sync_effects.arrow_targets.is_empty()):_update_aimed_skills()
			return
		if scene_id==18:return
		if scene_id==21:
			siege.advance(self)
			return
		if scene_id==20:
			_advance_twenty()
			return
	if (january_active or scene_id in [4,9,10,14,15,16,20,21]):
		if scene_id==14 and frame%12==0:dungeon.walk(self)
		if scene_id==10:escort_route.walk(self)
		if scene_id==9 and knight_released and frame%12==0:_advance_nine_patrol()
		for identity in ([1194] if scene_id==14 else [1214,1183] if scene_id==9 else [1214,1183,1178] if scene_id==10 else [1230,1223,1216,1209]):
			var caster := find_unit(identity)
			if not caster.is_empty() and caster["limits"]["hp"]>0:
				_update_summoner(caster,caster["group"],caster["lives"],reserves[identity]["summon_interval"])
		return
	if scene_id==7:
		for tower in [1246,1245]:
			if find_unit(tower)["side"]!=0:continue
			for timer in timers.duplicate():
				if timer["slot"] in ([1,2,3] if tower==1246 else [4,5,6]):timers.erase(timer)
		for event in recurring_events:
			if event["at"]>elapsed:continue
			_repeat_seven_group()
			event["at"]=elapsed+event_rng.randi_range(3600,18000)
			break
	for timer in timers.duplicate():
		if timer["at"]>elapsed:continue
		timers.erase(timer)
		if scene_id in [7,8,13]:_spawn_group(timer["group"],timer["center"],timer["radius"])
		elif timer.has("ai_parameter"):_set_group_ai(timer["group"],timer["ai_parameter"])
		else:_repeat_group();timers.append({"at":elapsed+int(rng.randi()%16200)+1800,"repeat":true})
		if scene_id==13:
			# 455EC0 stops the slot scan after a delivery. Later slots missed this decrement.
			for pending in timers:
				if pending["slot"]>timer["slot"]:pending["at"]+=2
		break # One timer delivery per local opportunity.
	if scene_id==17:
		for number in [45,46]:
			var unit := find_unit(1250-number)
			if unit.is_empty() or unit["source_state"]!=4 or ambushed.has(number):continue
			ambushed.append(number);var point: Array=spawn_points[rng.randi()%4]
			_spawn_group(number-31,Vector2i(point[0],point[1]),point[2],point[3])



func _update_recovery() -> void:
	for unit in units:
		if _inactive_student(unit):
			_update_inactive_recovery(unit)
			continue
		if unit["limits"]["hp"]<=0:continue
		for i in 2:
			var quantity: String=["hp","mp"][i]
			var limits: Dictionary=unit["limits"]
			if limits[quantity]>=limits[quantity+"_max"]:
				unit["recovery_clock"][i]=0
				continue
			unit["recovery_clock"][i]+=2
			var period:int=maxi(1,unit["recovery"][i])
			if departure.get("native_movement_version",0)>=27:
				var ticks:int=unit.recovery_clock[i]
				limits[quantity]=mini(limits[quantity+"_max"],limits[quantity]+int(ticks/period))
				unit.recovery_clock[i]=0 if limits[quantity]==limits[quantity+"_max"] else ticks%period
			elif unit["recovery_clock"][i]>=period:
				unit["recovery_clock"][i]=0
				limits[quantity]+=1


# Action 13 waits for animation completion, then for a timer strictly above 70.
# Action 11 enters on the next clock and updates the inactive student's record.
func _update_inactive_recovery(unit: Dictionary) -> void:
	if unit.source_state not in [2,3]:return
	var clocks := 2
	if unit.limits.hp==0:
		if unit.source_state!=3 or unit.dead_at<0:return
		if student_death_ticks.is_empty():
			student_death_ticks=JSON.parse_string(FileAccess.get_file_as_string("res://data/school_student_death_ticks.json"))
		if not unit.has("inactive_recovery_clock"):
			var animation_ticks: int=student_death_ticks[str(unit.job)][unit.facing]
			unit.inactive_recovery_clock=elapsed-2+animation_ticks+73
			unit.path.clear()
			unit.target=-1
			unit.recovery_clock=[0,0]
		if elapsed<unit.inactive_recovery_clock:return
		clocks=elapsed-unit.inactive_recovery_clock+1
		unit.limits.hp=1
	for i in 2:
		var key: String=["hp","mp"][i]
		if unit.limits[key]>=unit.limits[key+"_max"]:continue
		var period:=maxi(1,int(unit.recovery[i])/2 if i==0 else int(unit.recovery[i])*2)
		var timer:int=unit.recovery_clock[i]+clocks
		unit.limits[key]=mini(unit.limits[key+"_max"],unit.limits[key]+timer/period)
		unit.recovery_clock[i]=timer%period
	if unit.source_state==3 and unit.limits.hp==unit.limits.hp_max:
		unit.limits.mp=unit.limits.mp_max
		unit.source_state=2


static func skill_targets_unit(skill:int) -> bool:
	return skill in AIMED_SKILLS

func _field_range_mask(skill:int) -> bool:
	return (shared_skills and skill in PERSONAL_SKILLS) or (one_mission!=null and one_mission.patrols) or (scene_id>=48 and _uses_projected_movement() and skill in [31,57,59])

func skill_reach(id:int,skill:int) -> int:
	var unit:=find_unit(id)
	var rows:Dictionary=catalog.get("spells",{}).get("rows",{})
	if not unit.get("input",{}).get("equipped_skills",[]).has(skill) or not rows.has(str(skill)):return -1
	var row:=String(rows[str(skill)]).hex_decode()
	if skill in [2,20]:return unit.combat.attack_range
	if not skill_targets_unit(skill) and not _field_range_mask(skill):return row[18]
	return mini(32,row[18]+int(unit.input.attributes[1 if skill==11 else 2]*row[19]/100))

func can_cast_spell(id: int, skill: int) -> bool:
	if not ready or (not january_active and scene_id not in [1,2,3,4,6,9,10,11,13,14,15,16,18,20,21,22,24,29,31,32,33,35,41,44,45]) or _ending_phase!="active":return false
	var unit := find_unit(id)
	if not unit.get("controllable",false) or not unit.get("input",{}).get("equipped_skills",[]).has(skill) or not catalog.get("spells",{}).get("rows",{}).has(str(skill)):return false
	var shared:bool=shared_skills and skill in PERSONAL_SKILLS
	if shared:
		if id not in _participant_ids or unit.side!=0 or unit.source_state!=1 or unit.get("summon_phase","")!="":return false
		var pose:=str(31 if skill==29 else skill)+"_cast"
		if not catalog.skins[unit.skin_key].actions.has(pose):return false
	var first_mission: bool = one_mission!=null and one_mission.patrols
	var personal:bool=shared or january_active or scene_id in Winter.DATES or scene_id in [31,41]
	if (personal or first_mission) and unit.get("summon_phase","")!="":return false
	if skill_targets_unit(skill):
		if (skill in [2,75] and not january_active) or (not shared and not (first_mission and skill==20) and not january_active and scene_id not in [15,16,22,24,29,31,32,33,35,41,44,45]) or aimed_skills.has(id):return false
	elif skill in [29,31,48]:
		if skill==29 and not shared and not first_mission:return false
		if skill==48 and not january_active:return false
		if (not shared and not first_mission and not january_active and scene_id not in [15,16,21,22,24,29,31,32,33,35,41,44,45]) or (not personal and not healing_spell.is_empty()):return false
	elif (skill==55 and not january_active) or skill not in [55,57,59] or (not personal and not field_spell.is_empty()):return false
	var row := String(catalog["spells"]["rows"][str(skill)]).hex_decode()
	return not _inactive_student(unit) and unit.limits.hp>0 and unit.limits.mp>=row.decode_u16(8)


func _advance_twenty() -> void:
	var mask := String(catalog.spells.masks["3"]).hex_decode()
	for u in units:
		if u.controllable or u.limits.hp<=0:continue
		if u.life_kind==2:
			_update_summoner(u,u.group,u.lives,reserves[u.instance_id].summon_interval)
		if u.patrol>0 and frame%12==0 and u.summon_phase=="":
			var goal: Array=catalog.patrol_goals[u.patrol-1]
			_walk_patrol(u,Vector2i(goal[0],goal[1]),mask)
		if u.character_id in ([388,394] if scene_id==22 else [393,399]) and not phases.has(u.instance_id) and u.side in [0,5]:
			var closest := {}
			var distance: int=u.combat.attack_range+1
			for target in units:
				if not _admitted(u,target):continue
				var delta := _distance(u,target)
				if delta<distance:
					closest=target
					distance=delta
			if not closest.is_empty():
				u.target=unit_key(closest)
				_start_attack(u,closest)


func _advance_nine_patrol() -> void:
	var mask := String(catalog.spells.masks["3"]).hex_decode()
	for unit in units:
		if unit.get("source_ai_request")==[0,0,2,1]:_walk_patrol(unit,NINE_PATROL_GOAL,mask)


func _walk_patrol(u: Dictionary, goal: Vector2i, mask: PackedByteArray) -> void:
	# 47F6B0 resets the waypoint cursor. 47ED90/47F090 follow the route
	# requested by record+A2; actors engaged by the local guard AI resume later.
	if u.get("patrol_finished",false) or u.limits.hp<=0 or u.combat.movement_rate<=0:return
	if phases.has(unit_key(u)) or not u.path.is_empty() or (u.target>=0 and _admitted(u,find_unit(u.target))):return
	var delta: Vector2i=(u.cell-goal).abs()
	if delta.x<=3 and delta.y<=3 and mask[(3+delta.y)*7+3+delta.x]!=0:
		u.patrol_finished=true
		return
	u.path=_january_range_path(u,goal,3,mask) if _uses_projected_movement() else _paths_for(u).route(u.cell,goal,2,u.movement_type,_route_units(u))
	if not u.path.is_empty():u.destination=u.path.back()


# The release occupies its own animation before the recovery counter runs.
func _time_cast(unit: Dictionary, cast: Dictionary) -> void:
	cast.start=elapsed
	if not cast_timeline:return
	var actions: Dictionary=catalog.skins[unit.skin_key].actions
	var hold:=_release_duration(actions.get(unit.presentation_skill+"_attack",{}),unit.facing)
	cast.recovery=cast.release+hold
	cast.finish+=hold


static func _release_duration(poses: Dictionary, facing: String) -> int:
	var pose: Dictionary=poses.get(facing,{})
	var duration:=0
	var visible_end:=0
	for step in pose.get("steps",[]):
		duration+=int(step.duration_ticks)
		if not step.layers.is_empty():visible_end=duration
	# The first pose is already displayed on the release clock.
	return maxi(0,visible_end-1)


# 46D340 draws the remaining counters before their next decrement.
static func _counter_pixels(left: int, total: int, width: int) -> int:
	return (100*clampi(left,0,total)/maxi(1,total))*width/100


func cast_width(id: int, fraction: int, width := 40) -> int:
	if not cast_timeline:return 0
	if two_mission and two_mission.patrol and two_mission.patrol.pursuit:
		var pursuit = two_mission.patrol.pursuit
		var clock := elapsed+fraction
		if pursuit.stagger.has(id):
			# Action 8 installs the counter on entry, one clock after impact.
			var age: int = clock-pursuit.stagger[id]
			return _counter_pixels(61-age,60,width) if age>0 else 0
		if pursuit.active.has(id) and phases.has(id):
			var strike: Dictionary = phases[id]
			if clock<strike.start:return 0
			return _counter_pixels(strike.finish-clock,strike.finish-strike.end,width)
	var cast: Dictionary=aimed_skills.get(id,other_field_casts.get(id,{}))
	if field_spell.get("caster",-1)==id:cast=field_spell
	elif healing_spell.get("caster",-1)==id:cast=healing_spell
	if not cast.has("recovery"):
		var attack: Dictionary=phases.get(id,{})
		if not attack.has("gauge_prepare"):return 0
		var left:int=(attack.deadline-frame)*2-fraction
		match attack.stage:
			"cast":
				if attack.gauge_prepare==0:return 0
				return width-_counter_pixels(left,attack.gauge_prepare,width)
			"attack":return width
			"recover":return _counter_pixels(left+1,attack.recover_frames*2,width)
		return 0
	var now:=elapsed+fraction
	if now<cast.release:
		return width-_counter_pixels(cast.release-now+1,cast.release-cast.start,width)
	if now<cast.recovery:return width
	if now>=cast.finish:return 0
	return _counter_pixels(cast.finish-now+1,cast.finish-cast.recovery,width)


static func ground_cast_facing(delta: Vector2i) -> String:
	# 46C120 uses projected pixels, the original single-precision degrees and
	# the 23-degree sectors at 618768, including east for a zero displacement.
	var degrees := PackedFloat32Array([atan2(delta.y,delta.x)/0.017453288659453392])
	if degrees[0]<0: degrees[0]+=360
	const SECTORS := ["E","SE","SE","S","S","SW","SW","W","W","NW","NW","N","N","NE","NE","E"]
	return SECTORS[(int(degrees[0])%360)/23]


func cast_field_spell(id: int, cell: Vector2i, skill: int) -> bool:
	if not can_cast_spell(id,skill) or not inside(cell):return false
	if skill_targets_unit(skill):return cast_aimed_skill(id,at_cell(cell).get("instance_id",-1),skill)
	var unit := find_unit(id)
	var row := String(catalog["spells"]["rows"][str(skill)]).hex_decode()
	if _field_range_mask(skill):
		# The field-target branch of 47BED0 calls 4DDC60 and the 43C1D0 range mask.
		var reach:=skill_reach(id,skill)
		var delta:Vector2i=(unit.cell-cell).abs()
		if delta.x>reach or delta.y>reach or weapon_masks[reach][(reach+delta.y)*(2*reach+1)+reach+delta.x]==0:return false
	elif absi(cell.x-unit["cell"].x)+absi(cell.y-unit["cell"].y)>skill_reach(id,skill):return false
	if row[24]==4:
		# 47BC90 targets this tile's center, even when a character occupies it.
		unit.field_cast_facing=ground_cast_facing(cell*Vector2i(32,16)+Vector2i(16,8)-Vector2i(position(unit).floor()))
	unit["path"]=[]
	unit["destination"]=Vector2i(-1,-1)
	unit["target"]=-1
	phases.erase(id)
	if not shared_skills:unit["limits"]["mp"]-=row.decode_u16(8)
	unit["summon_phase"]="field_spell"
	if shared_skills or (one_mission and one_mission.patrols) or january_active or scene_id in [22,24,29,31,32,33,35,41,44,45]:
		unit["presentation_skill"]=str(31 if skill==29 else skill)
	unit["visual"]="cast"
	unit["visual_started_frame"]=frame
	var cast := {"skill":skill,"caster":id,"cell":cell,"release":elapsed+row.decode_u16(10),"finish":elapsed+row.decode_u16(10)+row.decode_u16(14),"released":false}
	_time_cast(unit,cast)
	if skill == 55 and departure.get("magic_ward_impacts",false):
		cast.target = at_cell(cell).get("instance_id",-1)
	if skill in [29,31,48]:
		cast.target=at_cell(cell).get("instance_id",-1)
		if healing_spell.is_empty():healing_spell=cast
		else:other_field_casts[id]=cast
	elif field_spell.is_empty():field_spell=cast
	else:other_field_casts[id]=cast
	_record_command([17 if skill==29 else 14 if skill==48 else 13 if skill==55 else 9 if skill==31 else 7 if skill==59 else 8,id,cell.x,cell.y])
	return true


# 47BED0/4DDF40 select the weapon reach for skill 20 and the agility branch for 11.
func cast_aimed_skill(id: int, target_id: int, skill: int) -> bool:
	if not skill_targets_unit(skill) or not can_cast_spell(id,skill):return false
	var caster:=find_unit(id)
	var target:=find_unit(target_id)
	if target.is_empty() or target.side!=5 or target.source_state!=1 or target.limits.hp<=0:return false
	var row:=String(catalog.spells.rows[str(skill)]).hex_decode()
	var reach:=skill_reach(id,skill)
	if _distance(caster,target)>reach:return false
	if not shared_skills:caster.limits.mp-=row.decode_u16(8)
	caster.target=-1
	caster.path=[]
	caster.destination=Vector2i(-1,-1)
	phases.erase(id)
	caster.summon_phase="aimed_skill"
	caster.presentation_skill=str(skill)
	_visual(caster,"cast")
	var release:=elapsed+row.decode_u16(10)
	aimed_skills[id]={"skill":skill,"target":target_id,"release":release,"finish":release+row.decode_u16(14),"released":false}
	_time_cast(caster,aimed_skills[id])
	_record_command([15 if skill==2 else 12 if skill==75 else 10 if skill==11 else 11,id,target_id])
	return true


# 478473 debits current MP on release; 4784A6 resets the personal-skill mode.
func _release_personal_skill(caster:Dictionary, skill:int, row:PackedByteArray) -> void:
	if shared_skills:
		caster.limits.mp=maxi(0,caster.limits.mp-row.decode_u16(8))
		personal_skill_released.emit(caster.instance_id,skill)


func _statue_damage(caster: Dictionary, target: Dictionary, damage: int) -> void:
	if damage<0 or target.limits.hp<=0:return
	target.limits.hp=maxi(0,target.limits.hp-damage)
	if target.limits.hp==0:
		_record_defeat(caster,target)
		target.dead_at=frame


var january_strike_impacts: Array=[]


func _update_aimed_skills() -> void:
	if map44_attack:map44_attack.advance(self,rng)
	if not january_strike_impacts.is_empty():preload("res://sim/school_january_strike.gd").advance(self)
	if map44_attack and not map44_attack.reactions.is_empty():map44_attack.advance_reactions(self)
	for id in aimed_skills.keys():
		var cast: Dictionary=aimed_skills[id]
		var caster:=find_unit(id)
		if caster.is_empty():
			aimed_skills.erase(id)
			continue
		if caster.limits.hp<=0 or (shared_skills and caster.source_state!=1) or elapsed>=cast.finish:
			caster.summon_phase=""
			caster.erase("presentation_skill")
			_visual(caster,"idle")
			aimed_skills.erase(id)
			continue
		if cast.released and elapsed>=cast.get("recovery",cast.finish):_visual(caster,"recover")
		if elapsed<cast.release:continue
		if cast.released and (not cast.has("arrow_start") or cast.has("arrow_fired")):continue
		var row:=String(catalog.spells.rows[str(cast.skill)]).hex_decode()
		if not cast.released:
			cast.released=true
			_visual(caster,"attack")
			_release_personal_skill(caster,cast.skill,row)
			if departure.get("arrow_impacts",false) and cast.skill in [11,20]:
				var signal_tick := sync_effects.arrow_tick(self,caster,cast.skill)
				if signal_tick >= 0:
					cast.arrow_start = cast.release + signal_tick
					caster.visual_started_frame = frame + 1
				elif departure.has("native_sha256"):continue
				# Early school catalogs without directional poses keep their immediate impact.
		if cast.has("arrow_start"):
			# Each logic update presents this clock and the following odd clock.
			# Prepare the source packet before its first visible interpolated frame.
			if elapsed+1 < cast.arrow_start:continue
			cast.arrow_fired = true
		var target:=find_unit(cast.target)
		if target.is_empty() or target.limits.hp<=0:continue
		if cast.skill==2:
			preload("res://sim/school_january_strike.gd").hit(self,caster,target)
			continue
		# 488AF0 -> 48A380/48A730 use selectors 4/4 (11) or 1/1 (20).
		var attack:=_packet(caster)
		if cast.skill==75:
			# 488BC0 invokes 488AF0. Both magnitude selectors are 12,
			# combining record +8 (intellect) with +4 (strength).
			var attr: Array=caster.input.attributes
			attack.power=int(int((attr[4]+attr[0]+row.decode_s16(32))*attr[4]/100)*row.decode_s16(34)/100)
			attack.power_range=int(int((attr[4]+attr[0]+row.decode_s16(36))*attr[4]/100)*row.decode_s16(38)/100)
		elif cast.skill==11:
			var agility:int=caster.input.attributes[1]
			attack.power+=row.decode_s16(32)+int(agility*row.decode_s16(34)/100)
			attack.power_range+=row.decode_s16(36)+int(agility*row.decode_s16(38)/100)
		else:attack.power_range=attack.power
		var presentation:Dictionary={}
		var damage:=Inputs.damage(attack,_packet(target),rng,cast.skill==75,presentation)
		# Each remaining aimed skill has a nonzero direct impact in 611538.
		# 488BC0 consumes delay, y, x. The nominated recipient has zero delay.
		var appearance
		if rng is RandomNumberGenerator:
			appearance = RandomNumberGenerator.new()
			appearance.seed = rng.seed
		else:
			appearance = preload("res://sim/school_native_battle_rng.gd").new()
		# Fork the battle state for the extra draws so existing traces replay.
		appearance.state = rng.state
		appearance.randi()
		var y := int(appearance.randi() % 20) - 10
		var x := int(appearance.randi() % 20) - 10
		if cast.has("arrow_start"):
			sync_effects.arrow_targets.append({"id":cast.target,"caster":id,"skill":cast.skill,
				"damage":damage,"reaction":presentation.get("reaction",-1),"start":cast.arrow_start,
				"due":cast.arrow_start+(3 if cast.skill==11 else 0),"offset":Vector2(x,y)})
			continue
		var feedback := _show_damage(target,cast.skill,damage,presentation.get("reaction",-1))
		feedback.frame = frame+1
		feedback.direct_skill = cast.skill
		feedback.offset = Vector2(x,y)
		_apply_aimed_damage(caster,target,cast.skill,damage,row,elapsed)
	if not sync_effects.arrow_targets.is_empty():_advance_arrows()
	for id in poisoned_statues.keys():
		var effect: Dictionary=poisoned_statues[id]
		var target:=find_unit(id)
		if target.limits.hp<=0 or elapsed>=effect.expiry:
			poisoned_statues.erase(id)
		elif elapsed>=effect.next:
			effect.next+=180 # 4903C0 emits one HP packet on the 180th source count.
			_statue_damage(find_unit(effect.caster),target,effect.damage)


func _advance_arrows() -> void:
	for impact in sync_effects.arrow_targets:
		if impact.has("applied") or elapsed < impact.due:continue
		impact.applied = true
		var target:=find_unit(impact.id)
		var caster:=find_unit(impact.caster)
		if target.is_empty() or caster.is_empty() or target.source_state!=1 or target.limits.hp<=0:continue
		var event:=_show_damage(target,impact.skill,impact.damage,impact.reaction)
		event.frame = frame+1
		event.effect_already_started = true
		var row:=String(catalog.spells.rows[str(impact.skill)]).hex_decode()
		_apply_aimed_damage(caster,target,impact.skill,impact.damage,row,impact.due)
	# The complete attached EFCT has ended within 60 clocks for both arrows.
	sync_effects.arrow_targets = sync_effects.arrow_targets.filter(func(a):return elapsed < a.start+60)


func _apply_aimed_damage(caster:Dictionary,target:Dictionary,skill:int,damage:int,row:PackedByteArray,clock:int) -> void:
	_statue_damage(caster,target,damage)
	if skill==20 and damage>0 and target.limits.hp>0:
		# 48B980/4828A0 condition 4. All four statue jobs have modifier zero.
		var scale:int=100-target.combat.body
		if (january_active or scene_id in [15,16,24,29,31,32,41,44,45]):scale=mini(100,scale+int(reserves[target.instance_id].poison_modifier))
		if scale<0:scale=100-scale
		var sense:int=caster.input.attributes[2]
		var duration:=int((row.decode_u16(28)+int(sense*row.decode_u16(30)/100))*scale/100)
		if duration>183:
			poisoned_statues[target.instance_id]={"caster":caster.instance_id,"expiry":clock+duration,"next":clock+180,
				"damage":int((row.decode_s16(40)+int(sense*row.decode_s16(42)/100))*scale/100)}


func _update_field_spell(cast: Dictionary = field_spell) -> void:
	if cast.is_empty():return
	var caster := find_unit(cast["caster"])
	if caster.is_empty():
		cast.clear()
		return
	if caster["limits"]["hp"]<=0 or (shared_skills and caster.source_state!=1) or elapsed>=cast["finish"]:
		caster["summon_phase"]=""
		caster.erase("presentation_skill")
		caster.erase("field_cast_facing")
		if cast_timeline:_visual(caster,"idle")
		cast.clear()
		return
	if cast.released and elapsed>=cast.get("recovery",cast.finish):_visual(caster,"recover")
	if cast["released"] or elapsed<cast["release"]:return
	cast["released"]=true
	caster["visual"]="attack"
	caster["visual_started_frame"]=frame
	var skill: int=cast["skill"]
	var row := String(catalog["spells"]["rows"][str(skill)]).hex_decode()
	_release_personal_skill(caster,skill,row)
	var sync_started := sync_effects.released(self, caster, cast)
	if sync_started and skill == 59 and departure.get("storm_impacts",false):
		return
	_resolve_field_targets(caster, cast, row, false)


func _resolve_field_targets(caster: Dictionary, cast: Dictionary, row: PackedByteArray, delayed_storm: bool) -> void:
	var skill := int(cast.skill)
	var attr: Array=caster["input"]["attributes"]
	var radius := mini(32,row[22]+int(attr[6]*row[23]/100))
	var mask := String(catalog["spells"]["masks"][str(radius)]).hex_decode()
	if skill in [29,31,48]:
		# 4843A0 draws once for the cast, then adds a separate 0..5 per ally.
		var healing_stat: int=attr[4] if skill==48 else attr[3]
		var base := row.decode_s16(32)+int(healing_stat*row.decode_s16(34)/100)
		var spread := row.decode_s16(36)+int(healing_stat*row.decode_s16(38)/100)
		if skill!=29 and spread>0:base+=int(rng.randi()%spread)
		for target in units:
			if target.source_state!=1 or target.limits.hp<=0:continue
			if target.side!=caster.side and not (scene_id==24 and target.side==4):continue
			var delta: Vector2i=(target.cell-cast.cell).abs()
			if delta.x>radius or delta.y>radius or mask[(radius+delta.y)*(2*radius+1)+radius+delta.x]==0:continue
			# 484080 emits Restore's fixed HP amount and effect 3032; its
			# original animation signals the HP/status event at tick 23.
			var amount: int=base if skill==29 else base+int(rng.randi()%6)
			var delay:=10+int(rng.randi()%50) if skill==29 else 20+int(rng.randi()%40)
			if target.instance_id==cast.target:delay=0
			# 4843A0 also draws two visual offsets. Effect 2034 sends its HP event at tick 19.
			var y:=int(rng.randi()%20)-10
			var x:=int(rng.randi()%20)-10
			healing_visuals.append({"id":target.instance_id,"skill":skill,"start":elapsed+delay,"offset":Vector2(x,y)})
			if healing_visuals.size()>64:healing_visuals.pop_front()
			var impact:={"id":target.instance_id,"amount":amount,"due":elapsed+delay+(23 if skill==29 else 19)}
			if skill==29:impact.restore=true
			healing_impacts.append(impact)
		return
	var attack := _packet(caster)
	# 4864B0 uses record bytes +8/+5 (intellect/agility) and +A (spirit).
	attack["power"]=int(int((attr[4]+attr[1]+row.decode_s16(32))*attr[4]/100)*row.decode_s16(34)/100)
	attack["power_range"]=int(int((attr[4]+attr[1]+row.decode_s16(36))*attr[4]/100)*row.decode_s16(38)/100)
	var targets := _allied_targets() if skill in [55,57] else enemies()
	if skill==59 and (shared_skills or january_active or scene_id in [9,14,15,16,20,21,22,24,29,31,32,33,35,41,44,45]):
		# 486749 scans the active list, including hostile bases (46AE20/43C1D0).
		targets=units.filter(func(u):return u.side==5 and u.source_state==1 and u.limits.hp>0)
	for target in targets:
		var delta: Vector2i=(target["cell"]-cast["cell"]).abs()
		if delta.x>radius or delta.y>radius or mask[(radius+delta.y)*(2*radius+1)+radius+delta.x]==0:continue
		if skill in [55,57]:
			if target["limits"]["hp"]>0:
				if (ward_impacts and skill == 57) or (skill == 55 and departure.get("magic_ward_impacts",false)):
					# 485BD0/485ED0 consume delay, vertical and horizontal draws per recipient.
					var rolls=rng
					if one_mission and one_mission.route_patrol:rolls=one_mission.route_patrol.rolls
					var delay:=10+int(rolls.randi()%50)
					if skill == 55 and target.instance_id == cast.target:delay = 0
					var y:=int(rolls.randi()%20)-10
					var x:=int(rolls.randi()%20)-10
					pending_wards.append({"id":target.instance_id,"start":elapsed+delay,"skill":skill,
						"program":3066 if skill == 55 else 3069,
						"offset":Vector2(x,y),"duration":row.decode_u16(28)+int(attr[4]*row.decode_u16(30)/100)})
					continue
				# 490180 stores effects 50 and 51 in the same kind-2 slot.
				# 48FE50 admits replacement when both priorities are 1.
				if january_active:target.erase("barrier_until" if skill==55 else "magic_ward_until")
				if skill == 55:target.magic_ward_started = elapsed
				target["magic_ward_until" if skill==55 else "barrier_until"]=elapsed+row.decode_u16(28)+int(attr[4]*row.decode_u16(30)/100)
			continue
		var hp: int=target["limits"]["hp"]
		if delayed_storm:
			var rolls = one_mission.route_patrol.rolls if one_mission and one_mission.route_patrol else rng
			var amount := Inputs.damage(attack, _packet(target), rolls, true)
			var delay := 10 + int(rolls.randi() % 50)
			var y := int(rolls.randi() % 20) - 10
			var x := int(rolls.randi() % 20) - 10
			sync_effects.storm_targets.append({"id":target.instance_id,"caster":cast.caster,
				"start":cast.start + 9 + delay, "amount":amount,"offset":Vector2(x,y)})
			continue
		var damage := Inputs.damage(attack,_packet(target),rng,true)
		_show_damage(target,skill,damage)
		target["limits"]["hp"]=maxi(0,hp-damage)
		if target["limits"]["hp"]==0:
			_record_defeat(caster,target)
			phases.erase(unit_key(target))
			target["path"]=[]
			target["target"]=-1
			target["dead_at"]=frame


func _advance_wards() -> void:
	for impact in pending_wards:
		# EFCT 3066 signals status on tick 0, EFCT 3069 on tick 23.
		var due:int=impact.start + (0 if impact.skill == 55 else 23)
		if elapsed<due or impact.has("applied"):continue
		impact.applied=true
		var target:=find_unit(impact.id)
		if target.is_empty() or target.source_state!=1 or target.limits.hp<=0:continue
		var kind := "magic_ward" if impact.skill == 55 else "barrier"
		target.erase("barrier_until" if impact.skill == 55 else "magic_ward_until")
		target[kind + "_started"]=due
		target[kind + "_until"]=due+impact.duration
	pending_wards=pending_wards.filter(func(item):return elapsed < item.start + (120 if item.skill == 55 else 48))


func _apply_healing_impacts() -> void:
	for i in range(healing_impacts.size()-1,-1,-1):
		var impact: Dictionary=healing_impacts[i]
		if elapsed<impact.due:continue
		var target:=find_unit(impact.id)
		if not target.is_empty() and target.source_state==1 and target.limits.hp>0:
			target.limits.hp=mini(target.limits.hp_max,target.limits.hp+impact.amount)
			# 491EF0 -> 492320. Poison is condition 4, column 2 of the
			# cleanse table. All five attribute bands clear that column at 100%.
			if impact.get("restore",false) and poisoned_statues.has(impact.id):
				rng.randi()
				poisoned_statues.erase(impact.id)
		healing_impacts.remove_at(i)


# An input can arrive between the two native clocks in a simulation frame.
func _supports_second_clock() -> bool:
	return departure.get("map02_exchange",false) or (departure.get("native_movement_version",0)>=43 and map44_movement)

func move_from_canvas(id:int, cell:Vector2i) -> bool:
	if _supports_second_clock() and _accumulator*float(catalog.interaction.logic_hz)>=0.5:
		return move_on_second_clock(id,cell)
	return command_move(id,cell)

func move_on_second_clock(id:int, cell:Vector2i) -> bool:
	if not _supports_second_clock():return false
	return _manual_move(id,cell,true)

func command_move(id: int, cell: Vector2i) -> bool:
	return _manual_move(id,cell,false)

func _manual_move(id:int,cell:Vector2i,second_clock:bool) -> bool:
	var accepted:=_sortie_move(id,cell,second_clock)
	if accepted and student_orders:
		var unit:=find_unit(id)
		unit.erase("ai_target")
		# 48E5D0 updates the defensive base to an explicit move destination.
		if unit.get("ai_strategy",StudentStrategy.STATIONARY)==StudentStrategy.DEFENSIVE and unit.destination==cell:unit.ai_base=cell
	return accepted


func can_command_student_ai(id:int) -> bool:
	return student_orders!=null and ready and _ending_phase=="active" and student_orders.eligible(find_unit(id))

func set_party_standby(enabled:bool) -> bool:
	if not student_orders or not student_orders.modern or (not departure.get("native_student_strategy",false) and not student_orders.has_individual_order):
		return super.set_party_standby(enabled)
	if not ready or _ending_phase!="active":return false
	var team:=controlled_units().filter(func(u):return student_orders.eligible(u))
	var mode:=StudentStrategy.STANDBY if enabled else StudentStrategy.OFFENSIVE
	if team.is_empty() or (party_standby==enabled and team.all(func(u):return u.get("ai_strategy",StudentStrategy.STATIONARY)==mode)):return false
	if not student_orders.load_masks(self):return false
	party_standby=enabled
	for unit in team:student_orders.set_mode(unit,mode)
	student_orders.has_individual_order=true
	_record_command([16,mode])
	return true

func command_student_ai(id: int, mode: int) -> bool:
	return student_orders!=null and student_orders.command(self,id,mode)

func _allow_blocked_terrain_order(unit: Dictionary, cell: Vector2i) -> bool:
	return departure.get("map01_blocked_orders",false) and player_ground_orders!=null and unit.controllable and inside(cell)

func _accept_occupied_goal(unit: Dictionary) -> bool:
	return player_ground_orders!=null and (player_ground_orders.ground_order_version!=0 or departure.get("native_ground_orders",false)) and unit.get("controllable",false)

func _sortie_move(id:int, cell:Vector2i, second_clock:bool) -> bool:
	if field_spell.get("caster",-1)==id or healing_spell.get("caster",-1)==id or aimed_skills.has(id) or other_field_casts.has(id):return false
	if (january_active or scene_id in [9,14,15,16,20,21,22,24,29,31,32,33,35,41,44,45]):
		var object := at_cell(cell)
		if (scene_id in Winter.DATES or scene_id==33) and object.get("side",-1) in [5,6] and object.get("category")==5:return command_attack(id,unit_key(object))
		if (scene_id==41 and object.get("side",-1)==6) or (scene_id==35 and object.get("side",-1)==5) or _hostile_base(object):return command_attack(id,unit_key(object))
	if _normal_healer(find_unit(id)):
		var ally := at_cell(cell)
		if _support_target(ally) and ally["limits"]["hp"]<ally["limits"]["hp_max"]:
			return command_attack(id,unit_key(ally))
	if scene_id in [1,2,3,11,20,21,22,24,29,31,32,33,35,41,44,45] and not at_cell(cell).is_empty() and not _accept_occupied_goal(find_unit(id)):return false
	if not player_ground_orders:return super.command_move(id,cell)
	planning_move=id
	planned_move={}
	var accepted:=super.command_move(id,cell)
	if accepted and map44_attack and map44_attack.reactions.has(id):map44_attack.reactions[id].goal=cell
	if accepted and not planned_move.is_empty():
		if departure.get("native_ground_orders",false):
			if not planned_move.has("requested_cell"):planned_move.requested_cell=cell
			if map44_attack and map44_attack.reactions.has(id):map44_attack.reactions[id].requested_cell=cell
		player_ground_orders.orders[id]=planned_move
		if second_clock:
			planned_move.delay+=1
			if not _trace_overflow:_trace.back().append(1)
	planning_move=-1
	planned_move={}
	return accepted

func position(unit:Dictionary) -> Vector2:
	if player_ground_orders and unit.has("native_pixel_fp") and (player_ground_orders.orders.has(unit.instance_id) or unit.path.is_empty()):
		return Vector2(unit.native_pixel_fp)/65536.0
	return super.position(unit)


func _advance_manual_move(unit:Dictionary) -> bool:
	if two_mission and two_mission.patrol and two_mission.patrol.handled.has(unit.instance_id):return true
	if one_mission and one_mission.route_patrol and not one_mission.gate_breached and not one_mission.retreating and one_mission.route_patrol.handled.has(unit.instance_id):return true
	if not player_ground_orders:return false
	if not map44_movement and not player_ground_orders.orders.has(unit.instance_id):
		unit.erase("native_pixel_fp")
		return false
	return player_ground_orders.advance(self,unit)



func _map44_party_sees(cell: Vector2i) -> bool:
	for spotter in units:
		if spotter.side!=0 or spotter.source_state!=1:continue
		var radius:int=spotter.combat.attack_rate if spotter.controllable else _summon_view(spotter)
		var delta:Vector2i=(spotter.cell-cell).abs()
		if delta.x>radius or delta.y>radius:continue
		var mask:PackedByteArray=weapon_masks[radius]
		if mask[(radius+delta.y)*(2*radius+1)+radius+delta.x]!=0:return true
	return false


func command_attack(id: int, target: int) -> bool:
	if map44_movement and departure.native_movement_version>=14:
		var object:=find_unit(target)
		if not object.is_empty() and object.side==5 and not _map44_party_sees(object.cell):return false
	if field_spell.get("caster",-1)==id or healing_spell.get("caster",-1)==id or aimed_skills.has(id) or other_field_casts.has(id):return false
	var accepted:=super.command_attack(id,target)
	if accepted:find_unit(id).erase("student_guard_target")
	if accepted and student_orders:find_unit(id).erase("ai_target")
	if accepted and map44_attack and map44_attack.reactions.has(id):map44_attack.reactions[id].goal=Vector2i(-1,-1)
	return accepted


func stop(id: int) -> bool:
	if field_spell.get("caster",-1)==id or healing_spell.get("caster",-1)==id or aimed_skills.has(id) or other_field_casts.has(id):return false
	var accepted:=super.stop(id)
	if accepted and map44_attack and map44_attack.reactions.has(id):map44_attack.reactions[id].goal=Vector2i(-1,-1)
	return accepted


func _repeat_seven_group() -> void:
	# T0007 sub20 requests one eliminated group among the original groups 1..15.
	var groups := range(1,16)
	for i in groups.size():
		var a := event_rng.randi_range(0,groups.size()-1)
		var b := event_rng.randi_range(0,groups.size()-1)
		var old: int=groups[a]
		groups[a]=groups[b]
		groups[b]=old
	var east := event_rng.randi_range(0,1)==1
	for group in groups:
		if units.any(func(u):return u.get("group",0)==group and u["side"]==5 and u["source_state"]==1):continue
		var parameters := [8,14,15] if east else [9,13,16,17]
		var parameter: int=parameters[event_rng.randi_range(0,parameters.size()-1)]
		_spawn_group(group,Vector2i(79,66) if east else Vector2i(12,82),10,parameter)
		break


func _repeat_group() -> void:
	var groups := []
	for group in range(1,16):
		if group==13:continue
		if group>=14 and _source_status(1205-(group-14))["state"] not in [2,3,4]:continue
		groups.append(group)
	for i in groups.size():
		var first := int(rng.randi()%groups.size());var second := int(rng.randi()%groups.size())
		var old: int=groups[first];groups[first]=groups[second];groups[second]=old
	for group in groups:
		if units.any(func(u):return u.get("group",0)==group and u["side"]==5 and u["source_state"]==1):continue
		var point: Array=spawn_points[rng.randi()%4]
		_spawn_group(group,Vector2i(point[0],point[1]),point[2],point[3]);break


func _check_before_actions() -> bool:
	# 4539B0 samples the six prayer regions after movement and combat.
	if (january_active or scene_id in [9,13,14,15,16,18,20,21,22,24,29,31,32,33,35,41,44,45]):return false
	return super._check_before_actions()


func _detect_trial_end() -> bool:
	var sub := -1
	var unavailable := controlled_units().filter(func(u):return u["character_id"]<=45).all(func(u):return u["limits"]["hp"]<=0 or _inactive_student(u))
	if scene_id==11:
		sub=eleven_mission.result(remaining_ticks,unavailable)
	elif scene_id==1:
		sub=one_mission.result(self,unavailable)
		if sub<0 and _ending_phase=="event20":return true
	elif scene_id==2:
		sub=two_mission.result(self,unavailable)
		if sub<0 and _ending_phase=="event20":return true
	elif scene_id==3:
		var held: Array[int] = []
		for id in [1248,1247,1246]:
			var object := find_unit(id)
			if object.side==0 and object.source_state==1:held.append(id)
		var clear := not units.any(func(u):return u.category==5 and u.side==5 and u.source_state in [1,3])
		for id in three_held.duplicate():
			if id not in held:
				three_held.erase(id)
				_three_event(23)
				return true
		for id in held:
			if id not in three_held:
				var index := three_held.size()
				if index==2 and clear:continue
				three_held.append(id)
				_three_event(20+index)
				return true
		var occupied := held.size()
		if occupied==3 and clear:sub=2 if _own_casualties==0 else 5
		if remaining_ticks==0:sub=11 if occupied<3 and not clear else 8
		elif unavailable:sub=14
	elif scene_id==4:
		# 433720 gives extermination priority over timeout and loss of the party.
		if not units.any(func(u):return u["category"]==5 and u["side"]==5 and u["source_state"] in [1,3]):
			sub=(2 if _own_casualties==0 else 5) if elapsed<=25200 else 8
		elif remaining_ticks==0:sub=11
		elif unavailable:sub=14
	elif scene_id in [29,31,32,41,44,45]:
		sub=siege.result(self)
	elif scene_id==24:
		sub=siege.result(self)
		if sub<0 and (siege as TwentyFour).check_event(self):return true
	elif scene_id==22:
		# 432100 dispatches case 0x16 to 4352F0. 4307B0 excludes
		# bases, chests and gates. No dormant opponent slots exist on MAP22.
		var clear := not units.any(func(u):return u.side==5 and u.category==5 and u.source_state==1)
		unavailable=controlled_units().all(func(u):return u.side!=0 or u.source_state in [0,2,3,4,5])
		if clear:
			sub=(2 if _own_casualties==0 else 5) if elapsed<=18000 else 8
		elif remaining_ticks==0:
			var tower := _source_status(1250-int(catalog.grade_objects[0]))
			sub=(3 if _own_casualties==0 else 6) if tower.used and tower.side==0 else 11
		elif unavailable:sub=14
	elif scene_id==33:
		unavailable=controlled_units().all(func(u):return u.source_state in [0,2,3,4,5])
		sub=ThirtyThree.terminal_sub(elapsed,ThirtyThree.cleared(units),unavailable)
	elif scene_id==35:
		# 435AA0 asks 4307B0 for active hostiles, then 430DF0 can override the grade.
		unavailable=controlled_units().all(func(u):return u.source_state in [0,2,3,4,5])
		if unavailable:
			sub=14
		elif not units.any(func(u):return u.side==5 and u.source_state==1):
			sub=2 if elapsed<=10800 else 5 if elapsed<=18000 else 8 if elapsed<=36000 else 11
	elif scene_id==21:
		sub=siege.result(self)
	elif scene_id==20:
		# 430DF0 -> 46A4C0 / 4695D0 counts own students in states 0,2..5.
		unavailable=controlled_units().filter(func(u):return u.side==0).all(func(u):return u.source_state in [0,2,3,4,5])
		# 435080: template 6 must have completed removal (469170).
		if _source_status(1244).state==4:
			var intact := true
			for number in catalog.grade_objects:
				var objective := _source_status(1250-number)
				if not objective.used or objective.side!=0 or objective.state in [2,3,4]:intact=false
			sub=(2 if _own_casualties==0 else 5) if intact else 8
		elif unavailable:sub=14 if elapsed<36000 else 11
	elif january_active:
		dungeon.track_exit(self,15)
		sub=january_deep.result(self,unavailable) if january_deep!=null else January.first_dungeon_result(self,unavailable)
	elif scene_id==16:
		sub=Dungeon.last_floor_result(self,unavailable)
	elif scene_id in [14,15]:
		sub=dungeon.result(self,unavailable)
		if scene_id==14 and sub<0:dungeon.advance(self)
	elif scene_id==9:
		var first := find_unit(1205)
		var second := find_unit(1204)
		var both_owned: bool=first.side==0 and second.side==0
		var destroyed: bool=first.source_state in [2,3,4] or second.source_state in [2,3,4]
		if not knight_released:
			if both_owned and not destroyed:
				knight_released=true
				for row in [[9,52,85],[10,2,3],[11,3,91]]:_spawn_group(row[0],Vector2i(row[1],row[2]),5)
				for group in [1,2]:_set_group_ai(group,2)
				_event_pages=_pages(20)
				_event_index=0
				_ending_phase="event20"
				_accumulator=0.0
				return true
			if not both_owned and destroyed:sub=12
		if sub<0:
			if _source_status(1203).state==4:
				var all_owned := [1207,1206,1205,1204].all(func(id):var u:=find_unit(id);return u.side in [0,4] and u.source_state not in [2,3,4])
				sub=(2 if _own_casualties==0 else 5) if all_owned else 8
			elif unavailable:sub=14
			elif remaining_ticks==0:sub=11
	elif scene_id==18:
		sub=castle.result(self,unavailable)
		if sub<0:castle.advance(self)
	elif scene_id==13:
		if prayer.check_event(self):return true
		if prayer.held(self):
			var defeated: bool=[1249,1248,1247].all(func(id):return _source_status(id)["state"] in [2,3,4])
			sub=(2 if _own_casualties==0 else 5) if defeated else 8
		elif remaining_ticks==0:sub=11
		elif unavailable:sub=14
	elif scene_id==10:
		if unavailable:sub=11
		elif find_unit(TenEscort.ELDER)["source_state"]==4:sub=14
		else:
			if escort_route.check_event(self):return true
			if escort_route.arrived:
				var owned: bool=catalog["grade_objects"].all(func(n):return find_unit(1250-n)["side"]==0)
				sub=(2 if _own_casualties==0 else 5) if owned else 8
	elif scene_id==6:
		# 433970 tests permanent removal of template 5 before the all-down branch.
		if find_unit(1245)["source_state"]==4:
			var owned: bool=catalog["grade_objects"].all(func(n):return find_unit(1250-n)["side"]==0)
			var clear := not units.any(func(u):return u["category"]==5 and u["side"]==5 and u["source_state"] in [1,3])
			sub=(2 if _own_casualties==0 else 5) if owned and clear else 8
		elif unavailable:sub=11
	elif scene_id==7:
		var escort := find_unit(1248)
		if rendezvous and _on_region(escort,"2"):
			var towers: bool=find_unit(1246)["side"]==0 and find_unit(1245)["side"]==0
			sub=(2 if _own_casualties==0 else 5) if towers else 8
		if unavailable:sub=11
		elif escort["source_state"]==4:sub=14
		if sub<0 and not rendezvous and controlled_units().any(func(u):return _on_region(u,"1")):
			_event_pages=_pages(1,1)
			_event_index=0
			_ending_phase="event20"
			_accumulator=0.0
			return true
	elif scene_id==8:
		var owned := 0;var hostile := 0
		for number in [3,4,5]:
			var unit := find_unit(1250-number)
			if unit["side"]==0:owned+=1
			elif unit["side"]==5:hostile+=1
		if elapsed>=108000:
			var all_owned := owned==3
			for number in [1,2,6]:all_owned=all_owned and find_unit(1250-number)["side"]==0
			sub=2 if all_owned and _own_casualties==0 else 5 if all_owned else 8 if owned==3 else 11
		elif hostile==3:sub=15
		elif unavailable:sub=14
	else:
		if _at_exit():
			if elapsed<54000:sub=14
			else:
				var complete := _training_objectives()
				sub=2 if complete.count(true)==3 and _own_casualties==0 else 5 if complete.count(true)==3 else 8 if complete.has(true) else 11
		if unavailable:sub=14
	if sub<0:return false
	ending_sub={2:2,5:8,8:11,11:11,14:14}[sub] if scene_id==1 else 5 if scene_id in [2,3] and sub in [2,5,8] else 14 if scene_id==2 else sub
	_terminal_choice={"tactical_result_selector":1 if sub in [2,3] else 2 if sub in [5,6] else 3 if sub==8 else 4 if sub in [11,12] else 5,"script_sub":ending_sub}
	var won: bool=(scene_id==29 and sub==11) or (scene_id==22 and sub in [2,3,5,6,8]) or (scene_id==33 and ThirtyThree.cleared(units)) or (scene_id==35 and sub!=14) or ((january_active or scene_id in [1,2,3,4,6,9,10,11,13,14,15,16,18,20,21,24,29,31,32,41,44,45]) and sub in [2,5,8])
	_begin_ending("mission_objectives_met" if won else "time_expired" if scene_id in [1,2,3,4,9,13,22,41,44] and sub==11 else "objective_destroyed" if scene_id==9 and sub==12 else "objective_destroyed" if scene_id in [18,24,31,32] and sub==11 else "squad_defeated" if unavailable else "bases_lost" if sub==15 else "training_ended" if scene_id==17 else "escort_lost" if sub==14 else "mission_objectives_met" if scene_id==7 else "defense_completed")
	return true


func _on_region(unit: Dictionary, region: String) -> bool:
	return unit["source_state"]==1 and unit["limits"]["hp"]>0 and catalog["regions"][region].has(unit["cell"].y*field_width+unit["cell"].x)


func _three_event(sub: int) -> void:
	_event_pages=_pages(sub)
	_event_index=0
	_ending_phase="event20"
	_accumulator=0.0


func advance_event() -> bool:
	if scene_id not in [1,2,3,7,9,10,13,24] or _ending_phase!="event20":return false
	_record_command([2])
	_event_index+=1
	if _event_index==_event_pages.size():
		if scene_id==24:
			(siege as TwentyFour).finish_event(self)
			return true
		if scene_id==9:
			_ending_phase="active"
			reason="knight_released"
			return true
		if scene_id==1:
			one_mission.finish_event(self)
			return true
		if scene_id in [2,3]:
			_ending_phase="active"
			return true
		if scene_id==13:
			prayer.finish_event(self)
			return true
		if scene_id==10:
			escort_route.finish_event(self)
			return true
		for identity in [1248,1247]:
			var ally := find_unit(identity)
			ally["side"]=0
			ally["controllable"]=true
		rendezvous=true
		_ending_phase="active"
		reason="escort_ready"
	return true


func _normal_healer(unit: Dictionary) -> bool:
	if (january_active or scene_id in [1,2,3,9,14,15,16,18,20,21,22,24,29,31,32,33,35,41,44,45]):return unit.get("normal_heal",false)
	return scene_id in [4,6,10,13] and unit.get("character_id")==8


func _support_target(unit: Dictionary) -> bool:
	if student_orders and (student_orders.use_default or student_orders.has_individual_order) and unit.get("side",-1)==0:
		return unit.source_state==1 and not _inactive_student(unit)
	return (unit.get("controllable",false) and not _inactive_student(unit)) or (scene_id==24 and unit.get("side")==4 and unit.get("instance_id") in [1240,1241]) or (scene_id==10 and unit.get("instance_id")==TenEscort.ELDER)


func _allied_targets() -> Array:
	var targets:=controlled_units().filter(func(u):return not _inactive_student(u))
	if scene_id==20:
		for id in [1246,1245]:
			var gate := find_unit(id)
			if gate.side==0 and gate.source_state==1:targets.append(gate)
	if scene_id==24:
		for id in [1240,1241]:
			var ally:=find_unit(id)
			if ally.side==4:targets.append(ally)
	if scene_id==10:targets.append(find_unit(TenEscort.ELDER))
	return targets


func _hostile_base(target: Dictionary) -> bool:
	return target.get("side",-1)==5 and target.character_id>=387 and target.character_id<=404


func _native_map44_targeting() -> bool:
	return scene_id==44 and departure.get("native_movement_version",1)>=4


func _admitted(unit: Dictionary, target: Dictionary) -> bool:
	if _inactive_student(unit) or _inactive_student(target):return false
	if one_mission and one_mission.patrols and not unit.is_empty() and not target.is_empty():
		if unit.character_id==393 and unit.side==0 and target.side==0:
			return _ending_phase=="active" and target.source_state==1 and target.limits.hp>0 and target.limits.hp*100<91*target.limits.hp_max
		if (unit.character_id==387 and unit.side==0 and target.side==5) or (unit.side==5 and target.character_id==411):
			return _ending_phase=="active" and target.source_state==1 and target.limits.hp>0 and unit.limits.hp>0
	if opening_patrol and departure.native_movement_version>=21 and unit.get("character_id")==324 and target.get("character_id")==413:
		return _ending_phase=="active" and unit.side==5 and target.side==0 and unit.source_state==1 and target.source_state==1 and unit.limits.hp>0 and target.limits.hp>0
	if _native_map44_targeting() and unit.get("character_id")==389 and target.get("character_id")==413:
		return _ending_phase=="active" and unit.side!=target.side and target.side in [0,5] and unit.source_state==1 and target.source_state==1 and unit.limits.hp>0 and target.limits.hp>0
	if (january_active or scene_id in Winter.DATES) and unit.get("controllable",false) and not target.is_empty() and unit.side==target.side:
		return _ending_phase=="active" and _normal_healer(unit) and _support_target(target) and unit.limits.hp>0 and target.limits.hp>0 and target.limits.hp<target.limits.hp_max
	if scene_id==31 and not unit.is_empty():
		# These survivors have source attack 271 (no target). Commands are movement and stop.
		if unit.character_id in [172,173,174]:return false
		if unit.controllable and not target.is_empty() and unit.side==target.side and not _normal_healer(unit):return false
	if scene_id in [29,32,41,44,45] and unit.get("controllable",false) and target.get("side",-1)==6:
		# Single-player faction table 618568: 0 -> 6 is relation 2,
		# admitted by 46A6A0 for manual attack (except 405/406 chests).
		return _ending_phase=="active" and unit.limits.hp>0 and target.limits.hp>0 and target.source_state==1 and target.character_id not in [405,406]
	if scene_id==24 and not unit.is_empty() and not target.is_empty() and target.side==4 and unit.side==5:
		return unit.character_id not in [413,394] and _ending_phase=="active" and unit.source_state==1 and target.source_state==1 and unit.limits.hp>0 and target.limits.hp>0
	if scene_id==35 and not unit.get("controllable",false):return false
	if scene_id in [20,21,22,24,29,31,32,33,41,44,45] and not unit.is_empty() and not target.is_empty():
		if unit.character_id in [388,389,393,394,395,399] or (scene_id==45 and unit.character_id in [392,398]):
			if _ending_phase!="active" or unit.source_state!=1 or target.source_state!=1 or unit.limits.hp<=0 or target.limits.hp<=0:return false
			if opening_patrol and departure.native_movement_version>=56 and unit.combat.attack_id==495 and unit.side==0 and target.side==5:return true
			if unit.character_id in [393,394,395,398]:return target.side==unit.side and target.limits.hp*100<91*target.limits.hp_max
			return target.side in [0,5] and target.side!=unit.side and (target.controllable or target.category==5 or target.character_id==412)
		if unit.side==5 and unit.category==5 and target.character_id==412:
			return _ending_phase=="active" and unit.limits.hp>0 and target.limits.hp>0 and target.side==0 and _distance(unit,target)<=unit.combat.attack_range+2
	if unit.get("character_id",-1) in range(411,415) and ((january_active or scene_id in [14,15,16,20,21,24,29,31,32,41,44,45]) or departure.get("date") in [[7,5],[8,4]]):
		return false # These gates have no attack target.
	# Manual target packet 48DAB7/48DBBD/48DBD5 excludes chests via 46A050.
	# The distinct automatic search at 47A9D0 requires the AI base flag.
	if (january_active or scene_id in [9,14,15,16,20,21,22,24,29,31,32,33,35,41,44,45]) and unit.get("controllable",false) and _hostile_base(target):
		return _ending_phase=="active" and unit.limits.hp>0 and target.limits.hp>0 and target.source_state==1
	if _ending_phase=="active" and _normal_healer(unit) and _support_target(target):
		return unit["limits"]["hp"]>0 and target["limits"]["hp"]>0 and target["limits"]["hp"]<target["limits"]["hp_max"]
	if scene_id==10 and unit.get("category")==5 and target.get("instance_id")==TenEscort.ELDER:
		return _ending_phase=="active" and unit.limits.hp>0 and target.limits.hp>0 and _distance(unit,target)<=unit.combat.attack_range+2
	if not super._admitted(unit,target):return false
	if (january_active or scene_id in [4,6,7,9,10,11,13,14,15,16,18,20,21,35]) and unit["category"]==5:
		# Local guards engage nearby targets, respecting their original reach.
		return _distance(unit,target)<=unit["combat"]["attack_range"]+2
	return true


func _packet(unit: Dictionary) -> Dictionary:
	var result := super._packet(unit)
	if (january_active or scene_id in [1,2,3,4,6,9,10,11,13,14,15,16,18,20,21,22,24,29,31,32,33,35,41,44,45]) and unit.get("barrier_until",0)>elapsed:
		var row := String(catalog["spells"]["rows"]["57"]).hex_decode()
		var intelligence: int=unit["input"]["attributes"][4] if unit.has("input") else String(reserves[unit_key(unit)]["record_hex"]).hex_decode()[8]
		# 4DF6F0 applies effect 50 to armor, body and evasion.
		result["armor"]=clampi(result["armor"]+row.decode_s16(32)+int(intelligence*row.decode_s16(34)/100),0,255)
		result["body"]=clampi(result["body"]+row.decode_s16(36)+int(intelligence*row.decode_s16(38)/100),0,100)
		result["evasion"]=clampi(result["evasion"]+row.decode_s16(40)+int(intelligence*row.decode_s16(42)/100),0,255)
	if january_active and unit.get("magic_ward_until",0)>elapsed:
		var row:=String(catalog.spells.rows["55"]).hex_decode()
		var intellect: int=unit.input.attributes[4] if unit.has("input") else String(reserves[unit_key(unit)].record_hex).hex_decode()[8]
		# 4DF880 writes snapshot +0B and +0A, with distinct caps.
		result.magic_body=clampi(result.magic_body+row.decode_s16(32)+int(intellect*row.decode_s16(34)/100),0,255)
		result.magic_resist=clampi(result.magic_resist+row.decode_s16(36)+int(intellect*row.decode_s16(38)/100),0,100)

	return result

func _phase_order() -> Array:
	var order:=super._phase_order()
	if two_mission and two_mission.patrol and two_mission.patrol.pursuit:
		return order.filter(func(id):return not two_mission.patrol.pursuit.active.has(id))
	if not opening_patrol or departure.native_movement_version<81:return order
	# Preserve other phase transitions. Due releases share a two-clock frame.
	var positions:Array[int]=[]
	var releases:Array=[]
	for i in order.size():
		var phase:Dictionary=phases[order[i]]
		if phase.stage!="cast" or phase.deadline>frame or not phase.has("notified_release_clock"):continue
		var slot:int=_participant_ids.find(order[i]) if order[i]<1000 else int(order[i])-1000
		positions.append(i)
		releases.append([clampi(phase.notified_release_clock,elapsed-1,elapsed),slot,order[i]])
	if releases.size()>1:
		releases.sort()
		for i in releases.size():order[positions[i]]=releases[i][2]
	return order


func tick() -> void:
	var before:=elapsed
	super.tick()
	if map44_movement and not map44_movement.pending_steps.is_empty():map44_movement.finish_steps(self)
	if elapsed!=before and opening_patrol and departure.native_movement_version>=76:
		for id in phases.keys():
			var phase:Dictionary=phases.get(id,{})
			if phase.get("signal_hit_clock",-1) in [elapsed-1,elapsed]:
				var hit_clock:int=phase.signal_hit_clock
				phase.erase("signal_hit_clock")
				var target:=find_unit(phase.target)
				var alive:bool=target.get("limits",{}).get("hp",0)>0
				_apply_attack_hit(find_unit(id),target)
				if departure.native_movement_version>=82 and alive and target.limits.hp<=0:
					target.defeat_clock=hit_clock
	if elapsed!=before and map44_attack and not map44_attack.staggers.is_empty():
		map44_attack.advance_staggers(self)
	if elapsed != before:
		battle_step_finished.emit()


func _hit(unit: Dictionary, target: Dictionary) -> void:
	if opening_patrol and departure.native_movement_version>=82 and not map44_attack.staggers.is_empty():
		var clock:int=phases.get(unit.instance_id,{}).get("notified_release_clock",-1)
		if clock==elapsed:map44_attack.draw_before_release(self,clock)
	if map44_attack and unit.combat.attack_id==442 and unit.side==5:
		map44_attack.begin(unit,phases.get(unit.instance_id,{}).get("animation_clock",elapsed))
		return
	if (_normal_healer(unit) and _support_target(target)) or (((one_mission and one_mission.patrols) or scene_id in [20,21,22,24,29,31,32,33,41,44,45]) and unit.character_id in [393,394,395,398] and unit.side==target.side):
		if not _admitted(unit,target) or _distance(unit,target)>unit["combat"]["attack_range"]:return
		# 48AAE0 category 5 allied branch -> 48B1B0 -> 482810 (positive HP).
		var amount: int=unit["combat"]["power"]
		var spread: int=unit["combat"]["power_range"]
		if spread>0:amount+=rng.randi()%spread
		if opening_patrol and departure.native_movement_version>=59 and unit.combat.attack_id==495:
			# 48B2B4 submits effect 2034 with the amount rolled at release.
			var release_clock:int=phases[unit.instance_id].get("release_clock",elapsed)
			healing_impacts.append({"id":target.instance_id,"amount":amount,"due":release_clock+19})
			return
		target["limits"]["hp"]=mini(target["limits"]["hp"]+amount,target["limits"]["hp_max"])
		return
	if opening_patrol and departure.native_movement_version>=80 and unit.controllable and unit.combat.attack_id==106:
		# 12 release, 100 recovery and four return-to-guard clocks precede
		# acceptance of a pending target; three more clocks reach phase 22.
		unit.next_notified_release=elapsed+12+2*int(phases[unit.instance_id].recover_frames)+7
	if opening_patrol and unit.controllable and ((departure.native_movement_version>=83 and unit.combat.attack_id in [105,108]) or (departure.native_movement_version>=85 and unit.combat.attack_id in [109,110])):
		var phase:Dictionary=phases[unit.instance_id]
		var release:int=phase.get("notified_release_clock",elapsed)
		if release<elapsed-1 or release>elapsed:release=elapsed
		phase.notified_release_clock=release
		var animation:int={105:53,108:25,109:47,110:47}[unit.combat.attack_id]
		unit.next_notified_release=release+animation+unit.combat.cast_ticks+7
	if opening_patrol and departure.native_movement_version>=76 and unit.controllable and unit.combat.attack_id==105:
		# The 53-clock release reaches its damage event 41 clocks after entry.
		var entry:int=phases[unit.instance_id].notified_release_clock if departure.native_movement_version>=83 else elapsed
		phases[unit.instance_id].signal_hit_clock=entry+41
		return
	_apply_attack_hit(unit,target)


func _apply_attack_hit(unit:Dictionary,target:Dictionary) -> void:
	var physical_reaction:=-1
	if opening_patrol and departure.native_movement_version>=78 and unit.controllable and unit.combat.attack_class!=2:
		if not _admitted(unit,target) or _distance(unit,target)>unit.combat.attack_range:return
		var hit:=Inputs.physical_hit(_packet(unit),_packet(target),rng)
		physical_reaction=hit.y
		_apply_damage(unit,target,hit.x,hit.y)
	else:
		super._hit(unit,target)
	if opening_patrol and departure.native_movement_version>=11 and (unit.combat.attack_id==489 or (departure.native_movement_version>=56 and unit.combat.attack_id==495) or phases.get(unit.instance_id,{}).get("notified_attack",false)) and not events.is_empty():
		var event:Dictionary=events.back()
		if event.frame==frame and event.attacker==unit.instance_id and event.target==target.instance_id and event.damage>=0:
			if departure.native_movement_version>=75 and Map44Patrol.FIRST_WAVE_PERIODS.has(target.instance_id):
				var hit_clock:int=clampi(phases.get(unit.instance_id,{}).get("notified_release_clock",elapsed),elapsed-1,elapsed)
				if target.get("candidate_hit_clock",-1)!=hit_clock:
					target.last_hit_candidate=unit.instance_id
					target.candidate_hit_clock=hit_clock
			if departure.native_movement_version>=72 and unit.combat.attack_id==108:
				var due:int=phases[unit.instance_id].get("notified_release_clock",elapsed)
				unit.last_release_clock=due if due in [elapsed-1,elapsed] else elapsed
				unit.last_release_enemy=target.instance_id
			rng.randi() # 482E4F chooses the impact effect variant.
			if departure.native_movement_version>=68 and phases.get(unit.instance_id,{}).get("notified_attack",false) and target.limits.hp>0 and (unit.combat.attack_class==2 or physical_reaction>=0):
				var mental:int=_packet(target).mental
				if physical_reaction==3 or (physical_reaction<0 and event.damage>3*mental):
					unit_voice_event.emit(target,109)
					map44_attack.interrupt(self,unit,target,elapsed)
				elif physical_reaction==2 or (physical_reaction<0 and event.damage>mental):
					unit_voice_event.emit(target,108)
					var release_clock:int=clampi(phases[unit.instance_id].get("notified_release_clock",elapsed),elapsed-1,elapsed)
					map44_attack.stagger(target,release_clock,departure.native_movement_version>=72)


func _training_objectives() -> Array:
	var result := [true,true,true]
	for unit in units:
		if unit["controllable"]:continue
		var role: int=unit["character_id"];var removed: bool=unit["source_state"] in [2,3,4]
		if role>=387 and role<=404:result[0]=result[0] and unit["side"]==0 and not removed
		elif role in [405,406]:result[1]=result[1] and unit["side"]==0 and not removed
		elif role>=411 and role<=414:result[2]=result[2] and unit["side"]==5 and removed
	return result


func _at_exit() -> bool:
	# Filled from this scene's logical event layer by the source exporter.
	for unit in controlled_units():
		if unit["source_state"]==1 and unit["limits"]["hp"]>0 and catalog.get("exit_cells",[]).has(unit["cell"].y*field_width+unit["cell"].x):return true
	return false


func result_inputs() -> Dictionary:
	var facts := _floor_result_inputs()
	if not facts.is_empty() and departure.get("record_result_times",false):
		if result_loot_time>=0:facts.clock_seed=result_loot_time
		if result_growth_time>=0:facts.growth_seed=result_growth_time
	if facts.is_empty() or completed_floor_facts.is_empty():return facts
	return Dungeon.aggregate(completed_floor_facts+[facts])

func _enemies_cleared() -> bool:
	var no_hostile := true
	for unit in units:
		if ((january_active or scene_id in [14,15,16,20,21,24,29,31,32,41,44,45]) or departure.date in [[7,5],[8,4]]) and unit.character_id in range(411,415):continue
		if unit["category"]==5 and unit["side"]!=0 and unit["source_state"] in [1,3]:
			no_hostile=false
			break
	if no_hostile:
		for identity in reserves:
			var raw := String(reserves[identity]["record_hex"]).hex_decode()
			if raw[0x96]!=3 and _source_status(identity)["state"]==0:
				no_hostile=false
				break
	return no_hostile


func _floor_result_inputs() -> Dictionary:
	if _ending_phase!="summary" or _terminal_choice.is_empty(): return {}
	var config := String(catalog["configuration_hex"]).hex_decode()
	var slots := []
	for index in range(16):
		var number := int(config[26+index])
		var unit := find_unit(1250-number) if number>0 else {}
		slots.append(int(unit.get("side",-1)==0))
	var no_hostile:=_enemies_cleared()
	if scene_id==22:no_hostile=not units.any(func(u):return u.side==5 and u.category==5 and u.source_state==1)
	if scene_id==33:no_hostile=ThirtyThree.cleared(units)
	if scene_id==35:no_hostile=not units.any(func(u):return u.side==5 and u.source_state==1)
	if scene_id==18:no_hostile=castle.cleared(self)
	var time_key := 0
	if config[17]>0:time_key=1 if elapsed<=config[17]*3600 else 2 if elapsed<=config[18]*3600 else 3
	return {"scene_id":scene_id,"result_selector":_terminal_choice["tactical_result_selector"],
		"time_key":time_key,"objective_slots":slots,"unit_condition_key":2 if no_hostile else 1,
		"units":_participant_ids.map(func(id):return _battle_stats[id].duplicate(true)),
		"clock_seed":4660,"growth_seed":4660}


func can_descend() -> bool:
	return (scene_id in [14,15] or (january_active and String(catalog.configuration_hex).hex_decode().decode_s16(2)>0)) and _ending_phase=="summary" and not _terminal_choice.is_empty() and remaining_ticks!=0 and controlled_units().any(func(u):return u.source_state==1 and u.limits.hp>0)


func next_floor():
	if not can_descend():return null
	var next=get_script().new()
	next.january_native_path=january_native_path
	var successor:=String(catalog.configuration_hex).hex_decode().decode_s16(2)
	if successor!=scene_id+1 or not next._open_scene(departure,"",successor):return null
	for u in controlled_units():
		var carried: Dictionary=next.find_unit(u.instance_id)
		carried.limits=u.limits.duplicate(true)
		carried.source_state=u.source_state
		if u.limits.hp<=0:carried.dead_at=0
	next.completed_floor_traces=completed_floor_traces+[battle_trace()]
	next.completed_floor_facts=completed_floor_facts+[_floor_result_inputs()]
	return next


func sortie_trace() -> Dictionary:
	if _uses_projected_movement():return {"version":3 if scene_id<=40 else 4,"floors":completed_floor_traces+[battle_trace()]}
	if completed_floor_traces.is_empty():return battle_trace()
	return {"version":2,"floors":completed_floor_traces+[battle_trace()]}


func advance_exit() -> void:
	super.advance_exit()
	if departure.has("native_sha256") and scene_id in [1,2,3,31,44] and _ending_phase=="summary" and not _terminal_choice.is_empty() and native_score.is_empty():
		if departure.get("record_result_times",false) and result_loot_time<0:result_loot_time=int(Time.get_unix_time_from_system())
		native_score=Native.score(departure,result_inputs())


func ending_snapshot() -> Dictionary:
	var result := super.ending_snapshot()
	result["scene_id"]=scene_id;result["elapsed"]=elapsed;result["script_sub"]=ending_sub
	result["text"]=[] if january_active and scene_id not in [40,68] and ending_sub in [2,5,8] else _pages(ending_sub)
	return result


func close() -> void:
	result_loot_time=-1
	result_growth_time=-1
	map44_movement=null
	student_orders=null
	shared_skills=false
	player_ground_orders=null
	opening_patrol=null
	map44_attack=null
	january_strike_impacts.clear()
	sync_effects.instances.clear()
	sync_effects.storm_targets.clear()
	sync_effects.arrow_targets.clear()
	healing_visuals.clear()
	pending_wards.clear()
	super.close();january_active=false;january_deep=null;completed_floor_traces.clear();completed_floor_facts.clear();eleven_mission=null;one_mission=null;two_mission=null;native_score.clear();three_held.clear();winter_attack_paths.clear();aimed_skills.clear();poisoned_statues.clear();siege=null;weapon_masks.clear();weapon_distances.clear();dungeon=null;knight_released=false;castle=null;prayer=null;escort_route=null;field_spell.clear();healing_spell.clear();other_field_casts.clear();healing_impacts.clear();recurring_events.clear();rendezvous=false;attack_paths=null;scene_id=0;elapsed=0;departure.clear();scene_scripts.clear();timers.clear();ambushed.clear();spawn_points.clear();ending_sub=-1
