extends PanelContainer

const UI = preload("res://scripts/ui/ui_kit.gd")
const Rules = preload("res://scripts/data/roster_rules.gd")

@onready var portrait: TextureRect = $Row/Portrait
@onready var title: Label = $Row/Box/Title
@onready var stats: Label = $Row/Box/Stats
@onready var techs: Label = $Row/Box/Techs
@onready var action: Button = $Row/Box/Action


func show_roster(card: PlayerCard, where: String) -> void:
	action.visible = false
	_fill(card, 72)
	title.text = "%s   %s   %s   %s   體能 %d" % [card.pos, card.display_name, UI.stars(card.stars), where, card.condition]
	techs.text = UI.tech_text(card)


func show_recruit(card: PlayerCard) -> void:
	action.visible = true
	action.text = "招募"
	action.theme_type_variation = &"AccentButton"
	_fill(card, 88)
	title.text = "%s   %s   %s   球探點 %d" % [card.display_name, card.pos, UI.stars(card.stars), card.cost]
	techs.text = "特殊技　" + UI.tech_text(card)
	action.disabled = GameState.ap < 1 or GameState.scout < card.cost


func _fill(card: PlayerCard, height: int) -> void:
	UI.apply_portrait(portrait, card.id, height)
	var keys: Array[String] = ["speed", "power", "passing", "catching", "intercept", "stamina"]
	var bits: PackedStringArray = []
	for key in keys:
		bits.append("%s %d" % [Rules.stat_name(card.pos, key), card.stat(key)])
	stats.text = "  ".join(bits)
