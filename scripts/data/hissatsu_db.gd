extends RefCounted
## 從 res://resources/hissatsu 載入 HissatsuDef。

const DIR := "res://resources/hissatsu"

static var _by_id: Dictionary = {}


static func get_def(id: String) -> HissatsuDef:
	_ensure()
	if _by_id.has(id):
		return _by_id[id]
	var missing := HissatsuDef.new()
	missing.id = id
	missing.display_name = id
	missing.kind = "none"
	missing.cost = 99
	return missing


static func _ensure() -> void:
	if not _by_id.is_empty():
		return
	var dir := DirAccess.open(DIR)
	if dir == null:
		push_error("找不到特殊技資源目錄")
		return
	for file in dir.get_files():
		var name := str(file)
		if not name.ends_with(".tres"):
			continue
		var def := load("%s/%s" % [DIR, name]) as HissatsuDef
		if def == null or def.id == "":
			continue
		_by_id[def.id] = def
