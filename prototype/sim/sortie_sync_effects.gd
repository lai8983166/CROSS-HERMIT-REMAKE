extends RefCounted
## The unit's release animation sends flag 4 to start the spell's target program.
static var attack_ticks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sortie_sync.json"))
var instances: Array[Dictionary] = []


func released(battle, caster: Dictionary, cast: Dictionary) -> void:
	if cast.skill not in [48, 59]:
		return
	var skin: Dictionary = battle.catalog.skins[caster.skin_key]
	var poses: Dictionary = skin.actions.get(str(cast.skill) + "_attack", {})
	var pose: Dictionary = poses.get(caster.facing, {})
	if pose.is_empty():
		return
	var key := "%s/%d/%d" % [skin.source.local_file.get_file().to_upper(), pose.block, pose.animation]
	if not attack_ticks.has(key):
		return
	# 4864B0 attaches 3072 to the caster with an offset to the requested tile.
	var offset := Vector2.ZERO
	if cast.skill == 59:
		offset = Vector2(cast.cell - caster.cell) * Vector2(32,16) + Vector2(16,8)
	instances.append({"skill":cast.skill, "caster":cast.caster, "offset":offset,
		"start":cast.release + int(attack_ticks[key])})
	if instances.size() > 64:
		instances.pop_front()
