extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const CARD := preload("res://scenes/ui/roster_card.tscn")

@onready var title: Label = $Margin/Column/Top/Title
@onready var list: VBoxContainer = $Margin/Column/Scroll/List


func _ready() -> void:
	theme = UI.ensure_theme()
	title.text = "球隊陣容  %d 人" % GameState.owned.size()
	$Margin/Column/Top/Back.pressed.connect(func() -> void: get_parent().show_hub())
	var starters := {}
	for slot in GameState.lineup.keys():
		starters[str(GameState.lineup[slot])] = str(slot)
	var people: Array = GameState.owned.duplicate()
	people.sort_custom(func(a: PlayerCard, b: PlayerCard) -> bool:
		if a.pos == b.pos:
			return a.display_name < b.display_name
		return a.pos < b.pos
	)
	for entry in people:
		var card := entry as PlayerCard
		var slot := str(starters.get(card.id, ""))
		var where := "先發 " + slot if slot != "" else "板凳"
		var row := CARD.instantiate() as PanelContainer
		list.add_child(row)
		row.show_roster(card, where)
