extends RefCounted
## Job 383 uses the original 50E palette and mixed normal/additive layers.
const Images:=preload("res://ui/sortie_flinch.gd")
const Limits:=preload("res://sim/school_combat_limits.gd")
const DIRECTIONS:=["SW","S","SE","W","E","NW","N","NE"]
static var table: Dictionary={}
var archive:=PackedByteArray()
var textures: Dictionary={}


static func track(unit: Dictionary) -> Dictionary:
	if table.is_empty():
		table=Limits._source_numbers(JSON.parse_string(FileAccess.get_file_as_string("res://data/map02_sentry_draws.json")))
	var index: int=table.actions[str(unit.sentry_action)][DIRECTIONS.find(unit.facing)]
	return table.tracks[index]


static func layers(unit: Dictionary,clock: int) -> Array:
	var runs: Array=track(unit).runs
	var age: int=maxi(0,clock-unit.sentry_started)
	var duration: int=runs.back()[0]
	age=mini(age,duration-1) if unit.sentry_action==7 else age%duration
	for run in runs:
		if age<run[0]:return run[1]
	return []


func load_archive(skin: Dictionary) -> bool:
	if not archive.is_empty():return true
	var path:=Images.root.path_join("DXANIM").path_join("50E.BIN")
	if FileAccess.get_sha256(path)!=skin.source.sha256:return false
	archive=FileAccess.get_file_as_bytes(path)
	return true


func present(host: Node2D,unit: Dictionary,skin: Dictionary,ground: Vector2,clock: int,additive: Material) -> void:
	if not load_archive(skin):return
	var group: Node2D=host.get_meta("sentry",null) if host.has_meta("sentry") else null
	if not group:
		# Keep both glows in the same foot bucket, between the two
		# existing effect hosts, even when another actor crosses it.
		group=Node2D.new()
		group.show_behind_parent=true
		host.add_child(group)
		host.set_meta("sentry",group)
	group.position=ground
	group.show()
	var rows:=layers(unit,clock)
	for i in rows.size():
		var row: Array=rows[i]
		var frame: int=row[0]
		if not textures.has(frame):
			textures[frame]=ImageTexture.create_from_image(Images.image(archive,frame,skin.palette_variant))
		var sprite: Sprite2D
		if i==group.get_child_count():
			sprite=Sprite2D.new()
			sprite.centered=false
			group.add_child(sprite)
		else:sprite=group.get_child(i)
		sprite.texture=textures[frame]
		sprite.position=Vector2(row[1],row[2])
		sprite.scale=Vector2(-1 if row[3]&1 else 1,-1 if row[3]&2 else 1)
		sprite.material=additive if row[4]==2 else null
		sprite.self_modulate=Color(1,1,1,row[5]/255.0)
		sprite.show()
	for i in range(rows.size(),group.get_child_count()):group.get_child(i).hide()
