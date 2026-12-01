extends RefCounted
## Supported data files are validated before publishing a new configuration.
const TITLES := "school_purchase_names.json"
const WALK := "walk_rules.json"
const ROOT := "user://mods"
static var _ready_once := false
static var _active: Dictionary = {}
static var _packages: Array = []
static var revision := 0

static func _valid_ids(values: Variant) -> bool:
	if not values is Array: return false
	for value in values:
		if not (value is float or value is int) or value != int(value): return false
	return true

static func _valid(name: String, data: Variant) -> bool:
	if name == TITLES:
		return data is Array and data.size() == 84 and data.all(func(v): return v is String)
	if not data is Dictionary: return false
	var objects: Variant = data.get("blocked_objects")
	return _valid_ids(data.get("blocked_terrain")) and _valid_ids(data.get("blocked_variant")) and (
		(objects is String and objects == "nonzero") or _valid_ids(objects))

static func reload_packages(root: String = ROOT) -> String:
	var files := {}
	var packages := []
	var base := DirAccess.open(root)
	if base == null and (DirAccess.dir_exists_absolute(root) or FileAccess.file_exists(root)):
		return "无法读取 " + root
	if base != null:
		var names := base.get_directories()
		names.sort()
		for id in names:
			var path := root.path_join(id).path_join("data")
			if not DirAccess.dir_exists_absolute(path): continue
			var directory := DirAccess.open(path)
			if directory == null: return "无法读取 " + path
			var hashes := {}
			for name in directory.get_files():
				if name not in [TITLES, WALK]: return "不支持的数据文件 " + id + "/data/" + name
				var file := FileAccess.open(path.path_join(name),FileAccess.READ)
				if file == null: return "无法读取 " + name
				var raw := file.get_as_text()
				var data: Variant = JSON.parse_string(raw)
				if not _valid(name,data): return "数据格式错误 " + id + "/data/" + name
				if name == WALK:
					for key in ["blocked_terrain","blocked_variant","blocked_objects"]:
						if data[key] is Array: data[key] = data[key].map(func(v): return int(v))
				hashes[name] = raw.sha256_text()
				files[name] = data
			if not hashes.is_empty(): packages.append({"id":id,"files":hashes})
	_active = files
	_packages = packages
	revision += 1
	_ready_once = true
	return ""

static func _ensure() -> void:
	if not _ready_once:
		_ready_once = true
		var error := reload_packages()
		if not error.is_empty(): push_warning(error)

static func manifest() -> Array:
	_ensure()
	return _packages.duplicate(true)

static func read_data(path: String) -> Variant:
	_ensure()
	if _active.has(path.get_file()): return _active[path.get_file()].duplicate(true)
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func school_save_path(path: String) -> String:
	_ensure()
	if not path.begins_with("user://") or _packages.is_empty(): return path
	var digest := JSON.stringify(_packages,"",true).sha256_text()
	return path.get_basename() + "." + digest + "." + path.get_extension()
