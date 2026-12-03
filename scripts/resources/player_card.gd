class_name PlayerCard
extends Resource
## 球員卡。模板放在 res://resources，存檔時複製成各自的狀態。

@export var id: String = ""
@export var display_name: String = ""
@export var pos: String = "RB"
@export var speed: int = 50
@export var power: int = 50
@export var passing: int = 50
@export var catching: int = 50
@export var intercept: int = 50
@export var stamina: int = 70
@export var techs: Array = []
@export var stars: int = 1
@export var cost: int = 0
@export var starter: bool = false
@export var condition: int = 100


func stat(key: String) -> int:
	match key:
		"speed":
			return speed
		"power":
			return power
		"passing":
			return passing
		"catching":
			return catching
		"intercept":
			return intercept
		"stamina":
			return stamina
		_:
			return -1


func set_stat(key: String, value: int) -> bool:
	match key:
		"speed":
			speed = value
		"power":
			power = value
		"passing":
			passing = value
		"catching":
			catching = value
		"intercept":
			intercept = value
		"stamina":
			stamina = value
		_:
			return false
	return true


func to_save() -> Dictionary:
	var list: Array = []
	for entry in techs:
		var tech := entry as TechLevel
		if tech == null:
			continue
		list.append({"id": tech.id, "level": tech.level})
	return {
		"id": id,
		"name": display_name,
		"pos": pos,
		"speed": speed,
		"power": power,
		"passing": passing,
		"catching": catching,
		"intercept": intercept,
		"stamina": stamina,
		"techs": list,
		"stars": stars,
		"cost": cost,
		"condition": condition,
	}


static func from_save(item: Dictionary) -> PlayerCard:
	var card := PlayerCard.new()
	card.id = str(item.get("id", ""))
	card.display_name = str(item.get("name", "球員"))
	card.pos = str(item.get("pos", "RB"))
	card.speed = int(item.get("speed", 50))
	card.power = int(item.get("power", 50))
	card.passing = int(item.get("passing", 50))
	card.catching = int(item.get("catching", 50))
	card.intercept = int(item.get("intercept", 50))
	card.stamina = int(item.get("stamina", 70))
	card.stars = int(item.get("stars", 1))
	card.cost = int(item.get("cost", 0))
	card.condition = clampi(int(item.get("condition", 100)), 0, 100)
	var levels: Array = []
	for entry in item.get("techs", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var tech := TechLevel.new()
		tech.id = str(entry.get("id", ""))
		tech.level = int(entry.get("level", 1))
		levels.append(tech)
	card.techs = levels
	return card
