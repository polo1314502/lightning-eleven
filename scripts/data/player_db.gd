extends RefCounted
## 從 res://resources/players 與 res://resources/cpu 載入球員卡。

const PLAYER_DIR := "res://resources/players"
const CPU_DIR := "res://resources/cpu"

static var _templates: Array = []
static var _cpu: Dictionary = {}


static func all_templates() -> Array:
	if _templates.is_empty():
		_templates = _load_cards(PLAYER_DIR)
	return _templates


static func cpu_roster() -> Dictionary:
	if _cpu.is_empty():
		var dir := DirAccess.open(CPU_DIR)
		if dir == null:
			push_error("找不到對手帳資源目錄")
			return {}
		for file in dir.get_files():
			var name := str(file)
			if not name.ends_with(".tres"):
				continue
			var card := load("%s/%s" % [CPU_DIR, name]) as PlayerCard
			if card == null:
				continue
			_cpu[name.trim_suffix(".tres")] = card
	var out := {}
	for slot in _cpu.keys():
		out[slot] = (_cpu[slot] as PlayerCard).duplicate(true)
	return out


static func _load_cards(path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(path)
	if dir == null:
		push_error("找不到球員資源目錄 " + path)
		return out
	var files: Array = []
	for file in dir.get_files():
		var name := str(file)
		if name.ends_with(".tres"):
			files.append(name)
	files.sort()
	for name in files:
		var card := load("%s/%s" % [path, name]) as PlayerCard
		if card != null:
			out.append(card)
	return out
