extends RefCounted
## The title lists player-owned files. Original installations can be mounted read-only.
const Native := preload("res://sim/school_ybc_save.gd")
const Mods := preload("res://sim/mod_loader.gd")
const LEGACY := ["user://school_playground.json","user://school_year_trial.json"]


static func _row(path: String, physical: String, label: String, game_date: String) -> Dictionary:
	var stamp := FileAccess.get_modified_time(physical)
	var dt := Time.get_datetime_dict_from_unix_time(stamp + 60 * int(Time.get_time_zone_from_system().bias))
	return {"path":path,"name":label,"date":game_date,"stamp":stamp,
		"time":"%04d/%02d/%02d %02d:%02d" % [dt.year,dt.month,dt.day,dt.hour,dt.minute]}


static func native_bytes(path: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != Native.SAVE_BYTES:
		return PackedByteArray()
	return file.get_buffer(Native.SAVE_BYTES)


static func entries() -> Array:
	var rows := []
	var folders := ["user://saves","user://original-school"]
	var external := OS.get_environment("CROSS_HERMIT_SAVEDATA")
	if not external.is_empty():
		folders.append(external)
	var seen := {}
	for folder: String in folders:
		var dir := DirAccess.open(folder)
		if not dir:
			continue
		for filename in dir.get_files():
			var path := ProjectSettings.globalize_path(folder.path_join(filename)).simplify_path()
			var key := path.to_lower() if OS.get_name() == "Windows" else path
			if seen.has(key):
				continue
			seen[key] = true
			var game_date := ""
			match filename.get_extension().to_lower():
				"sav":
					var raw := native_bytes(path)
					var fields := Native.decode(raw)
					if fields.is_empty():
						continue
					game_date = "%d年%02d月%d週" % [raw.decode_s16(0x1a4), (int(fields.date[0])-1)%12+1,fields.date[1]]
				"chschool":
					game_date = "返校紀錄"
				_:
					continue
			rows.append(_row(path,path,filename.get_basename(),game_date))
	for path: String in LEGACY:
		var physical := Mods.school_save_path(path)
		if not FileAccess.file_exists(physical):
			physical += ".bak"
		if FileAccess.file_exists(physical):
			rows.append(_row(path,physical,"學年進度" if path == LEGACY[1] else "學級進度","舊版重製存檔"))
	rows.sort_custom(func(a,b): return a.stamp > b.stamp if a.stamp != b.stamp else a.path < b.path)
	return rows
