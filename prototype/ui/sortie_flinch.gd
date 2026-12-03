extends RefCounted
## The three opening students use the same direction rows for actions 8/9.
## The old unit catalog already contains their full animation programs.
const Limits := preload("res://sim/school_combat_limits.gd")
const FIRST := {"N":36,"NW":37,"NE":37,"W":38,"E":38,"SW":39,"SE":39,"S":40}
const SOURCES := ["C1A","D1A","E0A"]
static var root := ""
static var programs := {}
var skins := {}


static func _entry(raw: PackedByteArray, block: int, index: int) -> int:
	var start:=raw.decode_u32(8+4*block)
	return start+raw.decode_u32(start+8+4*index)


static func image(raw: PackedByteArray, index: int, variant: int) -> Image:
	# Match school_field_export.skin_inputs, including the indexed zero
	# transparency and the external palette only for unmarked frames.
	var bmp:=_entry(raw,6,index)
	var palette:=bmp+54
	if variant>0 and raw[raw.decode_u32(40)+index]==0:palette=_entry(raw,7,variant-1)
	var colors:=PackedInt32Array()
	for i in 256:
		var rgb:=raw.decode_u32(palette+4*i)&0xffffff
		if rgb==0:rgb=raw.decode_u32(palette)&0xffffff
		colors.append((rgb>>16)|(rgb&0xff00)|((rgb&255)<<16)|(0xff000000 if i else 0))
	var w:=raw.decode_s32(bmp+18)
	var h:=raw.decode_s32(bmp+22)
	var start:=bmp+raw.decode_u32(bmp+10)
	var pixels:=PackedInt32Array()
	pixels.resize(w*h)
	for y in h:
		var row:=start+(h-1-y)*((w+3)&~3)
		for x in w:pixels[y*w+x]=colors[raw[row+x]]
	return Image.create_from_data(w,h,false,Image.FORMAT_RGBA8,pixels.to_byte_array())


func _skin(base: Dictionary) -> Dictionary:
	var archive:=String(base.source.local_file).get_file().get_basename().to_upper()
	if archive not in SOURCES:return {}
	var key:="%s/%d"%[archive,base.palette_variant]
	if skins.has(key):return skins[key]
	var path:=root.path_join("DXANIM").path_join(archive+".BIN")
	if FileAccess.get_sha256(path)!=base.source.sha256:return {}
	if programs.is_empty():
		var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/unit_sprites.json"))
		for name in SOURCES:programs[name]=Limits._source_numbers(catalog.units[name])
	var skin:={"frames":base.frames.duplicate(),"poses":{},"textures":{}}
	var raw:=FileAccess.get_file_as_bytes(path)
	for number in range(6,11)+range(36,46):
		var pose: Dictionary=programs[archive].anims[number]
		skin.poses[number]=pose
		for step in pose.steps:
			for layer in step.layers:
				var index: int=layer.frame
				if skin.frames.has(str(index)):continue
				var entry: Dictionary=programs[archive].frames[index].duplicate()
				entry.file=key+"/"+entry.file
				skin.frames[str(index)]=entry
				skin.textures[entry.file]=ImageTexture.create_from_image(image(raw,index,base.palette_variant))
	skins[key]=skin
	return skin


func pose(base: Dictionary,action: int,facing: String) -> Dictionary:
	var skin:=_skin(base)
	if skin.is_empty():return {}
	var number: int=FIRST[facing]+{2:-30,8:0,9:5}[action]
	var program: Dictionary=skin.poses[number].duplicate()
	program.flags=int(facing in ["NE","E","SE"])
	return {"skin":skin,"pose":program}
