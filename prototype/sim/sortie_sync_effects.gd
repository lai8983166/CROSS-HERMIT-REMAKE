extends RefCounted
## The unit's release animation sends flag 4 to start the spell's target program.
const WALKER_SLOT := {"N":"S", "NE":"SE", "E":"E", "SE":"NE",
	"S":"N", "SW":"NW", "W":"W", "NW":"SW"}
static var attack_ticks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sortie_sync.json"))
var storm_targets: Array[Dictionary] = []
var arrow_targets: Array[Dictionary] = []
var instances: Array[Dictionary] = []


func arrow_tick(battle, caster: Dictionary, skill: int) -> int:
	var skin: Dictionary = battle.catalog.skins[caster.skin_key]
	var poses: Dictionary = skin.actions.get(str(skill) + "_attack", {})
	var pose: Dictionary = poses.get(WALKER_SLOT[caster.facing], {})
	if pose.is_empty():return -1
	var key := "%s/%d/%d" % [skin.source.local_file.get_file().to_upper(), pose.block, pose.animation]
	return int(attack_ticks.get(key,-1))


func released(battle, caster: Dictionary, cast: Dictionary) -> bool:
	if cast.skill not in [48, 59]:
		return false
	var skin: Dictionary = battle.catalog.skins[caster.skin_key]
	var poses: Dictionary = skin.actions.get(str(cast.skill) + "_attack", {})
	var pose: Dictionary = poses.get(caster.facing, {})
	if pose.is_empty():
		return false
	var key := "%s/%d/%d" % [skin.source.local_file.get_file().to_upper(), pose.block, pose.animation]
	if not attack_ticks.has(key):
		return false
	# 4864B0 attaches 3072 to the caster with an offset to the requested tile.
	var offset := Vector2.ZERO
	if cast.skill == 59:
		offset = Vector2(cast.cell - caster.cell) * Vector2(32,16) + Vector2(16,8)
	instances = instances.filter(func(wave):return battle.elapsed < wave.start + (84 if wave.skill == 59 else 53))
	instances.append({"skill":cast.skill, "caster":cast.caster, "offset":offset,
		"cell":cast.cell, "start":cast.release + int(attack_ticks[key])})
	return true


func advance_storm(battle) -> void:
	for wave in instances:
		if wave.skill != 59 or wave.has("scanned") or battle.elapsed < wave.start + 9:
			continue
		wave.scanned = true
		var caster: Dictionary = battle.find_unit(wave.caster)
		if not caster.is_empty() and caster.source_state == 1 and caster.limits.hp > 0:
			var row := String(battle.catalog.spells.rows["59"]).hex_decode()
			battle._resolve_field_targets(caster, wave, row, true)
	for impact in storm_targets:
		# 3073 emits damage signal 8 on its original clock 8.
		if impact.has("applied") or battle.elapsed < impact.start + 8:
			continue
		impact.applied = true
		var target: Dictionary = battle.find_unit(impact.id)
		var caster: Dictionary = battle.find_unit(impact.caster)
		if caster.is_empty() or target.is_empty() or target.source_state != 1 or target.limits.hp <= 0:
			continue
		var event: Dictionary = battle._show_damage(target,59,impact.amount)
		event.effect_already_started = true
		event.frame = battle.frame + 1
		battle._statue_damage(caster, target, impact.amount)
		if target.limits.hp == 0:
			battle.phases.erase(impact.id)
			target.path = []
			target.target = -1
	storm_targets = storm_targets.filter(func(impact):return battle.elapsed < impact.start + 55)
